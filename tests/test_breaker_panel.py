"""Pinned model preservation and actual Lua routing, not native picking acceptance."""
import importlib.util
import json
import math
import os
from pathlib import Path
import shutil
import struct
import subprocess
import unittest

ROOT = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location('cockpit_breakers', ROOT/'Assets/Tools/cockpit_breakers.py')
builder = importlib.util.module_from_spec(spec)
spec.loader.exec_module(builder)
spec = importlib.util.spec_from_file_location('cockpit_radios', ROOT/'Assets/Tools/cockpit_radios.py')
radios = importlib.util.module_from_spec(spec)
spec.loader.exec_module(radios)


class BreakerPanelChecks(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.layout = json.loads(builder.LAYOUT.read_text())
        cls.runtime = (ROOT/'Cockpit/Shapes/cockpit_AH-6L.edm').read_bytes()
        cls.current = radios.strip(cls.runtime)
        cls.base = builder.original(cls.current, cls.layout)
        cls.generated, cls.measurements = builder.build(cls.base, cls.layout)

    def test_radio_tracks_over_exact_breaker_model(self):
        self.assertEqual(radios.animate(self.generated), self.runtime)
        offset = radios.end(self.runtime, radios.MODE)+256
        self.assertEqual(struct.unpack_from('<II', self.runtime, offset), (90, 3))
        keys = [struct.unpack_from('<5d', self.runtime, offset+8+i*40) for i in range(3)]
        self.assertEqual([k[0] for k in keys], [0, .5, 1])
        for a, b in zip(keys, keys[1:]):
            self.assertAlmostEqual(sum(x*y for x, y in zip(a[1:], b[1:])), math.cos(math.pi/8), places=5)
        offset = radios.end(self.runtime, radios.TUNE)+248
        self.assertEqual(struct.unpack_from('<III', self.runtime, offset), (1, 911, 2))
        self.assertAlmostEqual(math.hypot(*struct.unpack_from('<3d', self.runtime, offset+52)), .0015, places=6)
        self.assertEqual(struct.unpack_from('<III', self.runtime, offset+76), (1, 111, 5))

    def test_cockpit_transform_arguments_fit_declared_span(self):
        # Walk the pinned v10 transform table independently of the radio pass.
        # Combined nodes have separate position and rotation argument lists.
        data = self.runtime
        pool_size, = struct.unpack_from('<I', data, 5)
        names = data[9:9+pool_size].split(b'\0')
        declared, count = struct.unpack_from('<II', data, 8924)
        self.assertEqual((declared, count), (912, 508))
        pos = 8932
        references = []
        for _ in range(count):
            tag, length = struct.unpack_from('<II', data, pos)
            kind = names[tag]
            name = data[pos+8:pos+8+length].decode('ascii')
            pos += 16+length
            if kind == b'model::Node':
                continue
            if kind == b'model::TransformNode':
                pos += 128
                continue
            if kind == b'model::ArgVisibilityNode':
                widths = (16,)
            else:
                self.assertIn(kind, (b'model::ArgRotationNode', b'model::ArgPositionNode',
                                     b'model::ArgAnimationNode'))
                pos += 240
                widths = (32, 40, 0)  # position, rotation, unused scale
            for width in widths:
                tracks, = struct.unpack_from('<I', data, pos)
                pos += 4
                if not width:
                    self.assertEqual(tracks, 0, name)
                for _ in range(tracks):
                    arg, keys = struct.unpack_from('<II', data, pos)
                    self.assertLess(arg, declared, name)
                    references.append((name, arg))
                    pos += 8+keys*width
        self.assertEqual(struct.unpack_from('<I', data, pos)[0], 0xffffffff)  # root parent
        self.assertEqual([arg for name, arg in references if name == 'ar_ARC-210 chan/freq knob'],
                         [911, 111])

    def test_radio_pass_rejects_undersized_argument_span(self):
        for count in (456, 911):
            damaged = bytearray(self.runtime)
            struct.pack_into('<I', damaged, 8924, count)
            with self.assertRaises(ValueError):
                radios.strip(bytes(damaged))

    def test_append_only_model_and_generated_lua_match(self):
        self.assertEqual(self.current, self.generated)
        self.assertEqual(builder.sha(self.base), self.layout['baseline_edm_sha256'])
        self.assertEqual(self.current[:builder.NODE_COUNT], self.base[:builder.NODE_COUNT])
        self.assertTrue(self.current.endswith(self.base[builder.CONNECTOR_END:]),
                        'All original lights, mesh, materials, UVs and index bytes retained')
        self.assertEqual((ROOT/'Cockpit/Scripts/Systems/BreakerPanelData.lua').read_text(),
                         builder.runtime_lua(self.layout))
        self.assertEqual(struct.unpack_from('<I', self.current, builder.NODE_COUNT)[0], 508)

    def test_measured_grids_and_pick_geometry(self):
        rows = self.measurements
        self.assertEqual(len(rows), 52)
        self.assertEqual(sum(r['panel']=='MAIN' for r in rows), 30)
        self.assertEqual(sum(r['panel']=='RADIO' for r in rows), 22)
        self.assertEqual(len({r['connector'] for r in rows}), 52)
        tacan = next(r for r in rows if r['label']=='TACAN')
        self.assertEqual(tacan['connector'], 'AH6L_CB_RADIO_R3_C1')
        self.assertAlmostEqual(tacan['center'][0], -.06635, places=4)
        self.assertAlmostEqual(tacan['center'][2], -.01426, places=4)
        for row in rows:
            self.assertEqual(row['triangles'], 124)
            self.assertEqual(len(row['source_vertex_sha256']), 64)
            self.assertAlmostEqual(math.sqrt(sum(v*v for v in row['normal'])), 1)
            self.assertAlmostEqual(math.dist(row['center'], row['pick_matrix'][12:15]), .001)
            self.assertLessEqual(max(self.layout['hit_half_extents_m']), .006)
        for i, row in enumerate(rows):
            for other in rows[i+1:]:
                self.assertGreater(math.dist(row['center'], other['center']), .018,
                                   'Small click boxes cannot span adjacent heads')

    def test_original_transforms_parents_connectors_preserved(self):
        rows = builder.entries(self.layout)
        node_bytes = sum(len(builder.node_record(r['connector'], [0]*16)) for r in rows)
        parent_bytes = 4*len(rows)
        self.assertEqual(self.current[builder.NODE_COUNT+4:builder.PARENTS],
                         self.base[builder.NODE_COUNT+4:builder.PARENTS])
        self.assertEqual(self.current[builder.PARENTS+node_bytes:builder.GRAPH_END+node_bytes],
                         self.base[builder.PARENTS:builder.GRAPH_END])
        shift = node_bytes+parent_bytes
        self.assertEqual(self.current[builder.GRAPH_END+shift+12:builder.CONNECTOR_END+shift],
                         self.base[builder.GRAPH_END+12:builder.CONNECTOR_END])
        self.assertEqual(struct.unpack_from('<I', self.current, builder.GRAPH_END+shift+8)[0], 245)

    def test_label_uv_landmarks_identify_the_correct_grid_heads(self):
        self.assertEqual(builder.sha((ROOT/self.layout['label_texture']).read_bytes()),
                         self.layout['label_texture_sha256'])
        vertices = [struct.unpack_from('<15f', self.base, builder.VERTEX_START+i*60)
                    for i in range(builder.VERTICES)]
        indices = struct.unpack_from('<'+'H'*builder.INDICES, self.base, builder.INDEX_START+9)
        for landmark in self.layout['label_uv_landmarks_px']:
            px, py = landmark['pixel']
            point = (px/4096, py/4096-1)  # Pinned EDM/texture UV convention.
            hits = []
            for i in range(0, len(indices), 3):
                tri = [vertices[k] for k in indices[i:i+3]]
                a, b, c = [v[-2:] for v in tri]
                dx, dy = b[0]-a[0], b[1]-a[1]
                ex, ey = c[0]-a[0], c[1]-a[1]
                determinant = dx*ey-dy*ex
                if abs(determinant)<1e-14:
                    continue
                x, y = point[0]-a[0], point[1]-a[1]
                u, v = (x*ey-y*ex)/determinant, (dx*y-dy*x)/determinant
                if u>=0 and v>=0 and u+v<=1:
                    hits.append([tri[0][k]*(1-u-v)+tri[1][k]*u+tri[2][k]*v for k in range(3)])
            self.assertEqual(len(hits), 1, landmark)
            nearest = min(self.measurements, key=lambda r: math.dist(r['center'], hits[0]))
            self.assertEqual(nearest['connector'], landmark['connector'])
            self.assertLess(math.dist(nearest['center'], hits[0]), .025)

    def test_unknown_model_and_changed_connectors_fail_closed(self):
        for offset in (300, 1710000, len(self.current)-1):
            damaged = bytearray(self.current)
            damaged[offset] ^= 1
            with self.assertRaises(ValueError):
                builder.original(bytes(damaged), self.layout)
        damaged = bytearray(self.current)
        damaged[builder.PARENTS+10] ^= 1
        with self.assertRaises(ValueError):
            builder.original(bytes(damaged), self.layout)

    def test_runtime_files_and_safe_group_scope(self):
        runtime = json.loads((ROOT/'Build/runtime.json').read_text())['files']
        for name in ('BreakerPanel.lua', 'BreakerPanelData.lua'):
            self.assertIn('Cockpit/Scripts/Systems/'+name, runtime)
        unsupported = {r['label'] for r in self.measurements if not r.get('group')}
        self.assertTrue({'TOT', 'TRG', 'OIL TEMP', 'LASER', 'ARGUS 26VAC', 'DHI 26VAC'} <= unsupported)
        self.assertEqual(next(r for r in self.measurements if r['label']=='FUEL QTY')['group'], 'FQI')
        self.assertNotIn('PUMP', {r.get('group') for r in self.measurements})

    def test_actual_lua_click_and_electrical_owner(self):
        lua = os.environ.get('AH6L_TEST_LUA') or next(
            (p for name in ('lua5.1', 'luajit', 'lua') if (p := shutil.which(name))), None)
        if lua:
            subprocess.run([lua, 'tests/breaker_panel_tests.lua'], cwd=ROOT, check=True)
        elif importlib.util.find_spec('lupa'):
            from lupa.lua51 import LuaRuntime
            runtime = LuaRuntime()
            runtime.globals().AH6L_TEST_ROOT = ROOT.as_posix()+'/'
            runtime.execute((ROOT/'tests/breaker_panel_tests.lua').read_text())
        else:
            self.skipTest('Install Lua 5.1/LuaJIT or optional lupa for click routing tests')


if __name__ == '__main__':
    unittest.main()
