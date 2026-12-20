"""Load the supported official exporter in this Blender process only."""
from pathlib import Path
import importlib.util
import subprocess
import sys

PIN = '8562a71d07707a3194ddee4ad1fcf8e4a44ab50b'


def removable_avionics(model, scene):
    """Wrap all geometry and pick connectors in the same installation argument."""
    import bpy
    objects = list(model.all_objects)
    original = {obj: obj.matrix_world.copy() for obj in objects}
    mount = bpy.data.objects.new('AH6L_AvionicsKit', None)
    model.objects.link(mount)
    for obj in objects:
        if obj.parent is None:
            obj.parent = mount
        else:
            assert obj.parent in original, obj.name
    # Keep the mount at the authored cockpit origin in both states. Moving
    # the whole model out of view can leave it missing after installation.
    # The child devices separately inhibit picking while the kit is absent.
    for frame, installed in ((100, False), (150, True)):
        mount.VISIBLE = installed
        mount.keyframe_insert('VISIBLE', frame=frame)
    mount.animation_data.action.name = '928_AVIONICS_INSTALLED'
    scene.frame_set(100)
    assert not mount.VISIBLE
    mount.VISIBLE = True
    scene.view_layers[0].update()
    for obj, matrix in original.items():
        assert all(abs(a-b) < 1e-5 for row, old in zip(obj.matrix_world, matrix)
                   for a, b in zip(row, old)), obj.name


def load_exporter(root):
    root = Path(root)
    if subprocess.check_output(['git', 'rev-parse', 'HEAD'], cwd=root, text=True).strip() != PIN:
        raise ValueError('Use the pinned official EDM exporter revision')
    if subprocess.check_output(['git', 'status', '--porcelain', '--untracked-files=no'], cwd=root, text=True).strip():
        raise ValueError('Exporter checkout has tracked modifications')
    sys.path[:0] = [str(root), str(root/'io_scene_edm')]
    spec = importlib.util.spec_from_file_location('materials', root/'io_scene_edm/Materials/__init__.py',
                 submodule_search_locations=[str(root/'io_scene_edm/Materials')])
    module = importlib.util.module_from_spec(spec)
    sys.modules['materials'] = module
    spec.loader.exec_module(module)
    import io_scene_edm
    from utils import EDMPath
    EDMPath.full_plugin_path = str(root/'io_scene_edm')
    io_scene_edm.register()
    return io_scene_edm
