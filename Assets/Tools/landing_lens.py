"""Move the nose lamp's existing curved glass into a switchable emissive draw."""
# SPDX-License-Identifier: GPL-3.0-only
import math
import struct

import beacon_lenses

# Both lenses share the static exterior draw. The tail beacon's index removal
# shifts this entire draw; the belly beacon's removal is after the nose faces.
BELLY = beacon_lenses.LENSES[1]
VERTICES = BELLY.vertex_start - 2*beacon_lenses.INDICES
HEADER = BELLY.index_header - 2*beacon_lenses.INDICES
COUNT = BELLY.index_count - beacon_lenses.INDICES
FIRST = HEADER + 9 + 8442*6
INDICES = 494*3
START, POINTS = 8514, 267  # centre and seven rings of 38
DRAW_BYTES = 44 + POINTS*60 + 9 + INDICES*2


def split(data, spec, material_index):
    if struct.unpack_from('<BII', data, HEADER) != (1, COUNT, 5):
        raise ValueError('Expected beacon-adjusted static exterior indices')
    indices = struct.unpack_from(f'<{INDICES}H', data, FIRST)
    ids = set(range(START, START+POINTS))
    if set(indices) != ids:
        raise ValueError('Unexpected landing lens topology')
    center = spec['lights'][0]['position']
    if list(struct.unpack_from('<3f', data, VERTICES+8600*60)) != center:
        raise ValueError('Landing lens and light origin differ')
    for i in ids:
        x, y, z, slot = struct.unpack_from('<4f', data, VERTICES+i*60)
        if slot != 0 or math.dist((x, y, z), center) > .083:
            raise ValueError('Vertex outside the fixed landing lens')
    # Reuse the matching EXT_01 diffuse and normal maps, including when OFF.
    config = spec['landing_lens']
    mat = bytearray(data[BELLY.template:BELLY.template+beacon_lenses.MATERIAL_BYTES])
    if struct.unpack_from('<4I', mat, 397) != (38, 39, 190, 2):
        raise ValueError('Unexpected EXT_01 emissive template')
    struct.pack_into('<3f', mat, 377, *config['color'])
    struct.pack_into('<I', mat, 405, 208)
    struct.pack_into('<f', mat, 433, config['emissive_peak'])
    draw = (struct.pack('<11I', 79, 0, 0, 0, 0, material_index, 1, 0, 0xffffffff, POINTS, 15)
            +data[VERTICES+START*60:VERTICES+(START+POINTS)*60]
            +struct.pack('<BII', 1, INDICES, 5)
            +struct.pack(f'<{INDICES}H', *(i-START for i in indices)))
    result = bytearray(data)
    struct.pack_into('<I', result, HEADER+1, COUNT-INDICES)
    del result[FIRST:FIRST+2*INDICES]
    return bytes(result), bytes(mat), draw


def restore(data, draw):
    if len(draw) != DRAW_BYTES or struct.unpack_from('<BII', data, HEADER) != (1, COUNT-INDICES, 5):
        raise ValueError('Unexpected landing lens split')
    indices = struct.unpack_from(f'<{INDICES}H', draw, DRAW_BYTES-2*INDICES)
    if max(indices) >= POINTS:
        raise ValueError('Invalid landing lens index')
    result = bytearray(data)
    result[FIRST:FIRST] = struct.pack(f'<{INDICES}H', *(i+START for i in indices))
    struct.pack_into('<I', result, HEADER+1, COUNT)
    return bytes(result)
