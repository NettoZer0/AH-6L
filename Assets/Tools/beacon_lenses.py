"""Reassign only the two measured beacon caps and outer walls to emissive draws.

Offsets and vertex ranges refer to the hash-pinned, unmodified exterior EDM.
The original vertex buffers stay intact. Moving the selected triangles avoids
overlaying a second surface and preserves the tail's visibility control.
"""
# SPDX-License-Identifier: GPL-3.0-only
from dataclasses import dataclass
import math
import struct


@dataclass(frozen=True)
class Lens:
    argument: int
    template: int       # nav material using the same exterior diffuse/normal maps
    vertex_start: int
    index_header: int
    index_count: int
    slot: int           # local transform slot in the source draw
    control: int        # model node referenced by that slot
    wall: int           # first wall triangle
    cap: int            # first end-cap triangle
    wall_vertex: int
    cap_vertex: int

    def vertices(self):
        return [*range(self.wall_vertex, self.wall_vertex+54),
                *range(self.cap_vertex, self.cap_vertex+27)]

    def spans(self):
        start = self.index_header+9
        return ((start+6*self.wall, 52*3), (start+6*self.cap, 26*3))


LENSES = (
    Lens(191, 3820, 16789550, 17683670, 51414, 8, 210, 4623, 4935, 4187, 4511),
    Lens(192, 6005, 17786551, 18602191, 43968, 0, 0, 13880, 14192, 12790, 13110),
)
MATERIAL_BYTES = 437
INDICES = 78*3
DRAW_BYTES = 44+81*60+9+INDICES


def material(data, lens, peak):
    result = bytearray(data[lens.template:lens.template+MATERIAL_BYTES])
    if struct.unpack_from('<4I', result, 397) != (38, 39, 190, 2):
        raise ValueError('Expected nav material with two brightness keys')
    struct.pack_into('<3f', result, 377, 1, 0, 0)
    struct.pack_into('<I', result, 405, lens.argument)
    struct.pack_into('<f', result, 433, peak)
    return result


def split(data, spec):
    materials, draws = bytearray(), bytearray()
    result = bytearray(data)
    for i, lens in enumerate(LENSES):
        materials += material(data, lens, spec['beacon_emissive_peak'])
        fixture = spec['lights'][i+1]
        if fixture['argument'][1] != lens.argument:
            raise ValueError('Beacon lens and point light must flash together')
        # Single-control RenderNode, matching the inherited lens vertex format.
        draws += struct.pack('<11I', 79, 0, 0, 0, 0, 22+i, 1, lens.control, 0xffffffff, 81, 15)
        ids = lens.vertices()
        for v in ids:
            p = lens.vertex_start+60*v
            x, y, z, slot = struct.unpack_from('<4f', data, p)
            if slot != lens.slot or math.dist((x, y, z), fixture['position']) > .036:
                raise ValueError('Vertex outside the measured beacon lens')
            draws += data[p:p+12]+struct.pack('<f', 0)+data[p+16:p+60]
        if struct.unpack_from('<BII', data, lens.index_header) != (1, lens.index_count, 5):
            raise ValueError('Unexpected airframe index format')
        remap = {v: j for j, v in enumerate(ids)}
        draws += struct.pack('<BII', 0, INDICES, 5)
        for p, count in lens.spans():
            triangles = struct.unpack_from(f'<{count}H', data, p)
            draws += bytes(remap[v] for v in triangles)
        struct.pack_into('<I', result, lens.index_header+1, lens.index_count-INDICES)
    # Work back to front so all offsets still address the pinned source.
    for lens in reversed(LENSES):
        for p, count in reversed(lens.spans()):
            del result[p:p+2*count]
    return bytes(result), materials, draws


def restore(data, draws):
    """Invert the index remap before verifying the entire inherited file hash."""
    result = bytearray(data)
    for i, lens in enumerate(LENSES):
        if struct.unpack_from('<I', result, lens.index_header+1)[0] != lens.index_count-INDICES:
            raise ValueError('Unexpected split index count')
        struct.pack_into('<I', result, lens.index_header+1, lens.index_count)
        ids = lens.vertices()
        cursor = (i+1)*DRAW_BYTES-INDICES
        for p, count in lens.spans():
            indices = draws[cursor:cursor+count]
            if len(indices) != count or max(indices) >= len(ids):
                raise ValueError('Invalid beacon triangle')
            result[p:p] = struct.pack(f'<{count}H', *(ids[j] for j in indices))
            cursor += count
    return bytes(result)
