"""Bounded light-only tuning of the pinned inherited EDM v10; never installs.

Fixed-width light tuning, source sprites and emissive beacon and landing lenses.
The triangles retain their original positions, UVs and transform controls.
No installation or full model re-export.
"""
# SPDX-License-Identifier: GPL-3.0-only
import argparse
import hashlib
import json
import math
from pathlib import Path
import struct
import sys

sys.path.insert(0, str(Path(__file__).resolve().parent))
import light_sprites
import beacon_lenses
import landing_lens

ROOT = Path(__file__).resolve().parents[2]
LAYOUT = ROOT/'Assets/Source/ExteriorLights/layout.json'
POOL_END, MATERIAL_COUNT, MATERIAL_END, RENDER_COUNT = 1362, 1542, 9077, 91177


def augmented_pool(data, landing=True):
    pool = data[9:POOL_END].split(b'\0')
    require(len(pool) == 81, 'Unreviewed baseline string pool')
    pool = [s.decode('ascii') for s in pool]+list(light_sprites.STRINGS)
    if landing:
        pool.extend(light_sprites.SPOT_STRINGS)
    raw = b'\0'.join(s.encode('ascii') for s in pool)+b'\0'
    return pool, raw


def append_glow(data, spec):
    landing = 'landing_lens' in spec
    pool, raw = augmented_pool(data, landing)
    materials, records = light_sprites.additions(pool, spec)
    require(struct.unpack_from('<I', data, MATERIAL_COUNT)[0] == 19
            and struct.unpack_from('<I', data, RENDER_COUNT)[0] == 47, 'Unreviewed inherited tables')
    data, lens_materials, lenses = beacon_lenses.split(data, spec)
    if landing:
        data, lens, draw = landing_lens.split(data, spec, 24)
        spot, sprite = light_sprites.landing_spot(pool, spec, 25)
        lens_materials += lens+spot
        lenses += draw
        records += sprite
    return (data[:5]+struct.pack('<I', len(raw))+raw+data[POOL_END:MATERIAL_COUNT]
            +struct.pack('<I', 26 if landing else 24)+data[MATERIAL_COUNT+4:MATERIAL_END]+materials+lens_materials
            +data[MATERIAL_END:RENDER_COUNT]+struct.pack('<I', 54 if landing else 52)+data[RENDER_COUNT+4:]+lenses+records)


def strip_glow(data, spec):
    """Recover only the inherited ranges; exact regeneration checks appended bytes."""
    end = 9+struct.unpack_from('<I', data, 5)[0]
    pool = data[9:end].split(b'\0')
    landing = len(pool) == 88+len(light_sprites.SPOT_STRINGS)
    require(len(pool) == 88 or landing, 'Unreviewed candidate string pool')
    old_raw = b'\0'.join(pool[:81])
    require(len(old_raw) == POOL_END-9, 'Changed inherited pool')
    template = data[:5]+struct.pack('<I', len(old_raw))+old_raw
    names, _ = augmented_pool(template, landing)
    materials, records = light_sprites.additions(names, spec)
    shift = end-POOL_END
    first_glow = sha(data) == spec['first_glow_sha256']
    count = 0 if first_glow else len(beacon_lenses.LENSES)
    added = len(materials)+count*beacon_lenses.MATERIAL_BYTES
    draw_bytes = count*beacon_lenses.DRAW_BYTES
    moved = count*2*beacon_lenses.INDICES
    if landing:
        spot, sprite = light_sprites.landing_spot(names, spec, 25)
        added += beacon_lenses.MATERIAL_BYTES+len(spot)
        draw_bytes += landing_lens.DRAW_BYTES
        records += sprite
        moved += 2*landing_lens.INDICES
    expected = spec['baseline_bytes']+shift+added+draw_bytes+len(records)-moved
    require(len(data) == expected, 'Unknown candidate size')
    mc, me, rc = MATERIAL_COUNT+shift, MATERIAL_END+shift, RENDER_COUNT+shift+added
    tail = len(data)-len(records)-draw_bytes
    inherited = (template+data[end:mc]+struct.pack('<I', 19)+data[mc+4:me]
                 +data[me+added:rc]+struct.pack('<I', 47)+data[rc+4:tail])
    if first_glow:
        return inherited
    draws = data[tail:tail+draw_bytes]
    if landing:
        inherited = landing_lens.restore(inherited, draws[-landing_lens.DRAW_BYTES:])
        draws = draws[:-landing_lens.DRAW_BYTES]
    return beacon_lenses.restore(inherited, draws)


def require(value, message):
    if not value:
        raise ValueError(message)


def sha(data):
    return hashlib.sha256(data).hexdigest()


def inventory(data):
    require(data[:5] == b'EDM\x0a\0', 'Expected EDM v10')
    end = 9+struct.unpack_from('<I', data, 5)[0]
    pool = data[9:end].split(b'\0')
    marker = struct.pack('<II', 3, pool.index(b'CONNECTORS'))
    section = data.index(marker, end)
    pos = section+8
    count = struct.unpack_from('<I', data, pos)[0]
    require(count == 6, 'Unexpected inherited connector count')
    pos += 4
    for _ in range(count):
        kind, length = struct.unpack_from('<II', data, pos)
        require(kind == pool.index(b'model::Connector') and length < 100, 'Unexpected connector layout')
        pos += 8+length+16
    require(struct.unpack_from('<II', data, pos) == (pool.index(b'LIGHT_NODES'), 6), 'Expected six light nodes')
    pos += 8
    rows = []
    parents = struct.unpack_from('<340I', data, section-340*4)
    for _ in range(6):
        kind, length = struct.unpack_from('<II', data, pos)
        require(kind == pool.index(b'model::LightNode') and 0 < length < 100, 'Unexpected light layout')
        name = data[pos+8:pos+8+length].decode('ascii')
        body = pos+8+length
        node = struct.unpack_from('<I', data, body+20)[0]
        require(node < len(parents) and parents[node] == 0, 'Light must remain a root child')
        require(struct.unpack_from('<II', data, body+49) == (pool.index(b'model::AnimatedProperty<float>'), pool.index(b'_DUMMY_NAME_')), 'Unexpected brightness property')
        require(struct.unpack_from('<I', data, body+61)[0] == 2, 'Expected OFF/ON brightness keys')
        require(struct.unpack_from('<dfd', data, body+65) == (0, 0, 1), 'Changed OFF/ON key positions')
        require(struct.unpack_from('<II', data, body+113) == (pool.index(b'model::Property<float>'), pool.index(b'_DUMMY_NAME_')), 'Unexpected distance property')
        rows.append({'name': name, 'body': body, 'node': node,
                     'argument': struct.unpack_from('<I', data, body+57)[0],
                     'brightness': struct.unpack_from('<f', data, body+85)[0],
                     'distance': struct.unpack_from('<f', data, body+121)[0]})
        pos = body+150
    require(struct.unpack_from('<I', data, pos)[0] == pool.index(b'RENDER_NODES'), 'Unexpected light table end')
    return rows


def belly_spot_edits(body, matrix, config):
    """Shield the cabin using the belly fixture's existing downward axis."""
    require(math.dist(matrix[:3], (0, -1, 0)) < 1e-6, 'Expected downward belly strobe')
    angle, blend = config['outer_deg'], config['blend']
    require(0 < angle <= 170 and 0 < blend < 1, 'Invalid belly strobe cone')
    # EDM v10 stores full angles. The exporter applies blend to the cone's
    # radius after rounding the outer angle to float32.
    outer = struct.unpack('<f', struct.pack('<f', math.radians(angle)))[0]
    inner = 2*math.atan(math.tan(outer/2)*(1-blend))
    # Same-length light records. Replace the omni phi/theta placeholders
    # with the spot angle properties and disable specular glints.
    return [(body+24, b'\x00', b'\x01'),
            (body+93, struct.pack('<If', 75, 0), struct.pack('<If', 73, outer)),
            (body+105, struct.pack('<If', 76, 0), struct.pack('<If', 74, inner)),
            (body+133, struct.pack('<f', 1), struct.pack('<f', 0))]


def edits(data, spec):
    require(spec['schema'] == 1 and len(data) == spec['baseline_bytes'], 'Unreviewed model size/schema')
    rows = inventory(data)
    require([r['name'] for r in rows] == [r['name'] for r in spec['lights']], 'Unreviewed light inventory')
    changes = []
    for row, config in zip(rows, spec['lights']):
        require(row['node'] == config['node'], 'Changed light transform reference')
        transform = 63543+(row['node']-195)*164
        require(struct.unpack_from('<II', data, transform) == (67, 20)
                and data[transform+8:transform+28] == b'Fake Light Transform', 'Changed light placement node')
        matrix = struct.unpack_from('<16d', data, transform+36)
        require(list(matrix[12:15]) == config['position'], 'Changed measured light position')
        if row['node'] == 197 and 'belly_spot' in spec:
            changes.extend(belly_spot_edits(row['body'], matrix, spec['belly_spot']))
        for field, offset, fmt in (('argument', 57, '<I'), ('brightness', 85, '<f'), ('distance', 121, '<f')):
            old, new = config[field]
            if old != new:
                changes.append((row['body']+offset, struct.pack(fmt, old), struct.pack(fmt, new)))
    for lens in spec['nav_lenses']:
        offset = lens['offset']
        require(struct.unpack_from('<4I', data, offset) == (38, 39, 190, 2), 'Unreviewed nav emissive property')
        require(struct.unpack_from('<dfd', data, offset+16) == (0, 0, 1), 'Changed nav OFF/ON keys')
        if lens['peak'][0] != lens['peak'][1]:
            changes.append((offset+36, *(struct.pack('<f', v) for v in lens['peak'])))
    return sorted(changes)


def original(data, spec):
    digest = sha(data)
    if digest == spec['baseline_sha256']:
        return data
    # Historical trials are pinned in full. Recover their original fields from
    # the baseline values; only the current model must match today's tuning.
    historical = digest in (spec['previous_candidate']['sha256'], spec['first_glow_sha256'],
                             spec['first_lens_sha256'], spec['zoom_trial_sha256'],
                             spec['beacon_trial_sha256'], spec['position_trial_sha256'],
                             spec['landing_trial_sha256'], spec['ground_trial_sha256'])
    candidate = data
    if len(data) != spec['baseline_bytes']:
        data = strip_glow(data, spec)
    restored = bytearray(data)
    for offset, old, new in edits(data, spec):
        require(historical or data[offset:offset+len(new)] == new, 'Unknown light candidate; refusing replacement')
        restored[offset:offset+len(old)] = old
    require(sha(restored) == spec['baseline_sha256'], 'Non-light bytes changed; refusing replacement')
    if not historical:
        require(candidate == build(bytes(restored), spec), 'Added source-glow records differ from configuration')
    return bytes(restored)


def build(data, spec):
    base = original(data, spec)
    require(len(base) == spec['baseline_bytes'], 'Unexpected baseline size')
    result = bytearray(base)
    for offset, old, new in edits(base, spec):
        require(base[offset:offset+len(old)] == old, 'Unreviewed original light parameter')
        result[offset:offset+len(new)] = new
    return append_glow(bytes(result), spec)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--output', required=True, type=Path, help='Fresh external build directory')
    args = parser.parse_args()
    output = args.output.resolve()
    workdir = (ROOT/json.loads((ROOT/'development-workdir.json').read_text())['directory']/'build').resolve()
    require(output.is_relative_to(workdir) and not output.exists(), 'Choose a fresh external build output')
    require(not any(p.is_symlink() or getattr(p.lstat(), 'st_file_attributes', 0) & 0x400 for p in (output, *output.parents) if p.exists()), 'Linked output refused')
    spec = json.loads(LAYOUT.read_text())
    data = (ROOT/spec['model']).read_bytes()
    result = build(data, spec)
    output.mkdir(parents=True)
    (output/'AH-6L.edm').write_bytes(result)
    atlas = light_sprites.texture(spec['source_glow']['atlas_cells'])
    (output/'ah6l_lamp_glow.dds').write_bytes(atlas)
    receipt = {'baseline_sha256': spec['baseline_sha256'], 'input_sha256': sha(data),
               'output_sha256': sha(result), 'bytes': len(result),
               'edits': [{'offset': p, 'before': a.hex(), 'after': b.hex()} for p, a, b in edits(original(data, spec), spec)],
                'source_glow': spec['source_glow'], 'texture_sha256': sha(atlas),
                'landing_lens': spec['landing_lens'], 'belly_spot': spec['belly_spot'],
                'scope': 'Downward belly strobe, four sprite groups and three emissive lenses. Positions, UVs, controls and tested landing record preserved. DCS visual check pending.'}
    (output/'light-tuning.json').write_text(json.dumps(receipt, indent=2)+'\n', encoding='utf-8')
    print(json.dumps(receipt, indent=2))


if __name__ == '__main__':
    main()
