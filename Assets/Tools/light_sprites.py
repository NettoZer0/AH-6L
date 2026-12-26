"""Small EDM v10 fake-omni and directional glow additions; no real emitters.

Record layout checked against the pinned official exporter's FakeOmniLights.
This writer is limited to root-controlled, argument-luminance source sprites.
"""
# SPDX-License-Identifier: GPL-3.0-only
import math
import struct

STRINGS = ('fake_omni_lights2', 'shiftToCamera', 'sizeFactors', 'luminance',
           'model::FakeOmniLightsNode', 'ah6l_lamp_glow')
SPOT_STRINGS = ('fake_spot_lights2_wdir', 'maxDistance', 'minSizeInPixels',
                'coneSetup', 'model::FakeSpotLightsNode')


def ints(*values):
    return struct.pack('<'+'I'*len(values), *values)


def material(pool, argument, luminance, min_pixels, max_distance, shift, cone=None):
    """Ten-field material map, including one argument-animated luminance uniform."""
    key = lambda name: ints(pool.index(name))
    identity = [1 if i % 5 == 0 else 0 for i in range(16)]
    scalar = key('model::Property<float>')
    vector = key('model::Property<osg::Vec3f>')
    bias = scalar+key('shiftToCamera')+struct.pack('<f', shift)
    if cone is None:
        shader = 'fake_omni_lights2'
        uniforms = ints(2)+bias+vector+key('sizeFactors')+struct.pack('<3f', min_pixels, max_distance, 0)
    else:
        shader = 'fake_spot_lights2_wdir'
        uniforms = (ints(4)+bias+scalar+key('maxDistance')+struct.pack('<f', max_distance)
                    +scalar+key('minSizeInPixels')+struct.pack('<f', min_pixels)
                    +vector+key('coneSetup')+struct.pack('<3f', *cone))
    return (ints(10)+key('BLENDING')+b'\0'+key('DEPTH_BIAS')+struct.pack('<f', 0)
            +key('VERTEX_FORMAT')+ints(27)+b'\0'*27
            +key('TEXTURE_COORDINATES_CHANNELS')+ints(13)+b'\xff'*52
            +key('MATERIAL_NAME')+key(shader)+key('NAME')+key('')
            +key('SHADOWS')+b'\x01'+key('TEXTURES')+ints(1, 0, 0xffffffff)
            +key('ah6l_lamp_glow')+ints(2, 2)+key('')+ints(6)+struct.pack('<16f', *identity)
            +key('UNIFORMS')+uniforms
            +key('ANIMATED_UNIFORMS')+ints(1)+key('model::AnimatedProperty<float>')
            +key('luminance')+ints(argument, 2)+struct.pack('<dfdf', 0, 0, 1, luminance))


def render_record(pool, name, material_index, lights):
    name = name.encode('ascii')
    result = (ints(pool.index('model::FakeOmniLightsNode'), len(name))+name
              +ints(0, 0, 0, material_index, 1, 0, 0, len(lights)))
    for position, uv_start, uv_end, size in lights:
        # Exporter stores float32 vertex positions in a Vec3d, and reverses V.
        position = struct.unpack('<3f', struct.pack('<3f', *position))
        result += (struct.pack('<3d', *position)
                   +struct.pack('<5fI', uv_start[0], uv_end[1], uv_end[0], uv_start[1], size, 0))
    return result


def landing_spot(pool, spec, material_index):
    """One front-facing sprite on the fixed beam axis, using the white atlas cell."""
    config = spec['landing_lens']['glow']
    glow, lamp = spec['source_glow'], spec['lights'][0]
    if lamp['node'] != 195 or lamp['argument'][1] != 208 or glow['atlas_cells'] != 4:
        raise ValueError('Review landing lamp attachment, switch and texture')
    inner, outer = config['inner_deg'], config['outer_deg']
    if not 0 <= inner < outer < 90:
        raise ValueError('Expected a forward landing glow cone')
    cone = (math.cos(math.radians(inner)), math.cos(math.radians(outer)), 0)
    mat = material(pool, 208, config['luminance'], config['min_pixels'], glow['max_distance'],
                   glow['shift_to_camera'], cone)
    name = config['name'].encode('ascii')
    pitch = math.radians(config['pitch_deg'])
    # EDM v10 FakeSpotLights: root control, one source, front UVs, no back face.
    draw = (ints(pool.index('model::FakeSpotLightsNode'), len(name))+name
            +ints(0, 1, 1, 2, 2, 0, material_index, 1, 0, 0, 0, 0, 0, 1)
            +struct.pack('<3d5fI', *lamp['position'], .5, 1, .75, 0, config['size'], 0)
            +struct.pack('<4fB3f', 0, 1, 0, 1, 0, math.cos(pitch), math.sin(pitch), 0))
    return mat, draw


def additions(pool, spec):
    glow = spec['source_glow']
    if glow['texture'] != 'ah6l_lamp_glow' or not -.05 <= glow['shift_to_camera'] <= 0:
        raise ValueError('Review texture/occlusion changes before generating')
    groups = glow['groups']
    if [g['argument'] for g in groups] != [190, 191, 192]:
        raise ValueError('Source glow must retain existing electrical/flash arguments')
    cells = glow['atlas_cells']
    if cells not in (3, 4) or any(not 0 <= l['cell'] < cells for g in groups for l in g['lights']):
        raise ValueError('Unknown lamp texture layout')
    nodes = {r['node']: r['position'] for r in spec['lights']}
    materials, records = [], []
    for i, group in enumerate(groups):
        materials.append(material(pool, group['argument'], group['luminance'], group['min_pixels'],
                                  glow['max_distance'], glow['shift_to_camera']))
        lights = [(nodes[l['node']], (l['cell']/cells, 0), ((l['cell']+1)/cells, 1), group['size'])
                  for l in group['lights']]
        records.append(render_record(pool, group['name'], 19+i, lights))
    return b''.join(materials), b''.join(records)


def texture(cells=4):
    """Procedural RGBA DDS: three nav colors plus a dedicated beacon in newer models."""
    if cells not in (3, 4):
        raise ValueError('Unknown lamp texture layout')
    cell, width, height = 64, 64*cells, 64
    colors = ((255, 24, 16), (16, 255, 48), (255, 255, 255))
    pixels = bytearray()
    for y in range(height):
        for x in range(width):
            r = math.hypot(((x % cell)+.5-cell/2)/(cell/2), (y+.5-cell/2)/(cell/2))
            # A solid center survives subpixel sampling. Feather to zero inside
            # each cell so a neighboring lamp cannot bleed into the fringe.
            halo = max(0, 1-r/.95)**2
            if x//cell == 3:
                # Bright warm center fading to red before the soft outer halo.
                # Keep the steady port light independent of both flashing lights.
                hot = max(0, min(1, (.29-r)/.18))
                color = (255, round(24+140*hot), round(12+76*hot))
                core = max(0, min(1, (.46-r)/.24))
                alpha = round(255*max(core, halo))
            else:
                color = colors[x//cell]
                core = max(0, min(1, (.38-r)/.2))
                alpha = round(255*max(core, halo*.8))
            pixels.extend((*color, alpha))
    # DDS_HEADER with uncompressed RGBA, pitch and no mip chain.
    header = ints(124, 0x100f, height, width, width*4, 0, 0)+b'\0'*44
    header += ints(32, 0x41, 0, 32, 0xff, 0xff00, 0xff0000, 0xff000000)
    header += ints(0x1000, 0, 0, 0, 0)
    return b'DDS '+header+pixels
