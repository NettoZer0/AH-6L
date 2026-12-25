"""Add click-only connectors and reapply the radio pass on a pinned inherited cockpit.

The connector step preserves every original transform, connector, shader, light,
animation and render/UV/index byte. No DCS files or official
exporter are needed. Unsupported pins/layouts fail closed. Output is external.
"""
# SPDX-License-Identifier: GPL-3.0-only
import argparse
import hashlib
import json
import math
from pathlib import Path
import struct
import sys

ROOT = Path(__file__).resolve().parents[2]
LAYOUT = ROOT/'Assets/Source/BreakerPanel/layout.json'
NODE_COUNT, PARENTS, GRAPH_END, CONNECTOR_END = 8904, 135404, 137228, 143267
OLD_NODES, OLD_CONNECTORS = 456, 193
# Pinned render record 50: material11 (CPT_2), static root control0.
VERTICES, VERTEX_START, INDEX_START, INDICES = 43284, 1703724, 4300764, 155769


def require(value, message):
    if not value:
        raise ValueError(message)


def sha(data):
    return hashlib.sha256(data).hexdigest()


def entries(layout):
    require(layout.get('schema') == 1, 'Unsupported breaker layout schema')
    require(set(layout['panels']) == {'MAIN', 'RADIO'}, 'Unexpected panels')
    require([len(r) for r in layout['panels']['MAIN']] == [10, 10, 10]
            and [len(r) for r in layout['panels']['RADIO']] == [5, 5, 5, 5, 2], 'Review all 52 heads')
    rows = []
    for panel in ('MAIN', 'RADIO'):
        for r, row in enumerate(layout['panels'][panel], 1):
            for c, item in enumerate(row, 1):
                name = f'AH6L_CB_{panel}_R{r}_C{c}'
                rows.append(dict(item, panel=panel, row=r, column=c, connector=name))
    return rows


def node_record(name, matrix):
    name = ('Connector Transform '+name).encode('ascii')
    return struct.pack('<II', 56, len(name))+name+b'\0'*8+struct.pack('<16d', *matrix)


def connector_record(name, index):
    name = name.encode('ascii')
    return struct.pack('<II', 60, len(name))+name+b'\0'*8+struct.pack('<II', index, 0)


def original(data, layout):
    """Accept only the pinned base or this exact append-only connector layout."""
    if sha(data) == layout['baseline_edm_sha256']:
        return data
    rows = entries(layout)
    node_size = sum(len(node_record(r['connector'], [0]*16)) for r in rows)
    conn_size = sum(len(connector_record(r['connector'], 0)) for r in rows)
    parent_size = 4*len(rows)
    shift = node_size+parent_size
    require(len(data) > CONNECTOR_END+shift+conn_size, 'Truncated candidate')
    require(struct.unpack_from('<I', data, NODE_COUNT)[0] == OLD_NODES+len(rows), 'Unknown node inventory')
    require(struct.unpack_from('<I', data, GRAPH_END+shift+8)[0] == OLD_CONNECTORS+len(rows), 'Unknown connector inventory')
    base = (data[:NODE_COUNT]+struct.pack('<I', OLD_NODES)+data[NODE_COUNT+4:PARENTS]
            +data[PARENTS+node_size:GRAPH_END+node_size]
            +data[GRAPH_END+shift:GRAPH_END+shift+8]+struct.pack('<I', OLD_CONNECTORS)
            +data[GRAPH_END+shift+12:CONNECTOR_END+shift]+data[CONNECTOR_END+shift+conn_size:])
    require(sha(base) == layout['baseline_edm_sha256'], 'Unreviewed cockpit bytes; refusing edit')
    expected, _ = build(base, layout)
    require(data == expected, 'Existing added connectors differ from the reviewed layout')
    return base


def measure_heads(data):
    """Weld static triangles, isolate repeated caps, then identify their two grids."""
    require(len(data) == 16463538 and data[:5] == b'EDM\x0a\0', 'Unexpected pinned model structure')
    require(struct.unpack_from('<II', data, VERTEX_START-8) == (VERTICES, 15), 'Vertex layout changed')
    require(data[INDEX_START] == 1 and struct.unpack_from('<I', data, INDEX_START+1)[0] == INDICES, 'Index layout changed')
    vertices = [struct.unpack_from('<4f', data, VERTEX_START+i*60) for i in range(VERTICES)]
    indices = struct.unpack_from('<'+'H'*INDICES, data, INDEX_START+9)
    require(max(indices) < VERTICES, 'Invalid triangle indices')
    welded, parents, faces = {}, {}, []

    def find(i):
        while parents[i] != i:
            parents[i] = parents[parents[i]]
            i = parents[i]
        return i

    for j in range(0, len(indices), 3):
        tri = indices[j:j+3]
        if not all(vertices[i][3] == 0 for i in tri):
            continue
        ids = []
        for i in tri:
            key = tuple(round(v, 6) for v in vertices[i][:3])
            k = welded.setdefault(key, len(welded))
            parents.setdefault(k, k)
            ids.append(k)
        root = find(ids[0])
        for k in ids[1:]:
            parents[find(k)] = root
        faces.append((ids[0], tri))
    groups = {}
    for root, tri in faces:
        groups.setdefault(find(root), []).append(tri)
    components = []
    for tris in groups.values():
        ids = sorted({i for t in tris for i in t})
        low = [min(vertices[i][k] for i in ids) for k in range(3)]
        high = [max(vertices[i][k] for i in ids) for k in range(3)]
        components.append({'triangles': len(tris), 'vertex_indices': ids, 'bounds': [low, high],
                           'center': [(a+b)/2 for a, b in zip(low, high)]})
    heads = [c for c in components if c['triangles'] == 124 and max(b-a for a, b in zip(*c['bounds'])) < .012]
    rings = [c for c in components if c['triangles'] == 16]
    require(len(heads) == 52, 'Expected exactly 52 independently identified cap components')
    main = sorted((c for c in heads if c['center'][1] < -.58), key=lambda c: (-round(c['center'][0], 4), c['center'][2]))
    radio = sorted((c for c in heads if c['center'][1] >= -.58), key=lambda c: (round(c['center'][0], 4), -c['center'][2]))
    require(len(main) == 30 and len(radio) == 22, 'Unexpected breaker grids')
    for cap in main+radio:
        nearest = min(rings, key=lambda r: math.dist(r['center'], cap['center']))
        direction = [cap['center'][i]-nearest['center'][i] for i in range(3)]
        require(.009 < math.sqrt(sum(x*x for x in direction)) < .012, 'Cap/base alignment changed')
        length = math.hypot(*direction[:2])
        cap['normal'] = [direction[0]/length, direction[1]/length, 0]
        cap['source_vertex_sha256'] = sha(b''.join(data[VERTEX_START+i*60:VERTEX_START+(i+1)*60] for i in cap['vertex_indices']))
    return main+radio


def build(base, layout):
    require(sha(base) == layout['baseline_edm_sha256'], 'Only the pinned baseline may be patched')
    rows, heads = entries(layout), measure_heads(base)
    half = layout['hit_half_extents_m']
    require(len(half) == 3 and all(0 < v <= .006 for v in half), 'Oversized/invalid picking box')
    require(0 <= layout['normal_standoff_m'] <= .002, 'Invalid picking standoff')
    new_nodes, new_connectors, measurements = [], [], []
    for i, (row, cap) in enumerate(zip(rows, heads)):
        nx, ny, _ = cap['normal']
        center = [cap['center'][j]+cap['normal'][j]*layout['normal_standoff_m'] for j in range(3)]
        matrix = [ny*half[0], -nx*half[0], 0, 0,
                  nx*half[1], ny*half[1], 0, 0, 0, 0, half[2], 0, *center, 1]
        new_nodes.append(node_record(row['connector'], matrix))
        new_connectors.append(connector_record(row['connector'], OLD_NODES+i))
        measurements.append(dict(row, **cap, pick_matrix=matrix))
    result = (base[:NODE_COUNT]+struct.pack('<I', OLD_NODES+len(rows))+base[NODE_COUNT+4:PARENTS]
              +b''.join(new_nodes)+base[PARENTS:GRAPH_END]+b'\0'*(4*len(rows))
              +base[GRAPH_END:GRAPH_END+8]+struct.pack('<I', OLD_CONNECTORS+len(rows))
              +base[GRAPH_END+12:CONNECTOR_END]+b''.join(new_connectors)+base[CONNECTOR_END:])
    return result, measurements


def runtime_lua(layout):
    lines = ['-- Generated by Assets/Tools/cockpit_breakers.py; click-only, no pull animations.',
             '-- Shared labels control the same integration group; nil groups have no electrical effect.', 'return {']
    for row in entries(layout):
        fields = [f'{key}={json.dumps(row[key])}' for key in ('connector', 'label', 'group') if key in row]
        if row.get('shared'):
            fields.append('shared=true')
        lines.append('    {'+','.join(fields)+'},')
    return '\n'.join(lines+['}', ''])


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--model', type=Path, default=ROOT/'Cockpit/Shapes/cockpit_AH-6L.edm')
    parser.add_argument('--output', type=Path, required=True, help='Fresh external development-workdir build directory')
    args = parser.parse_args()
    sys.path.insert(0, str(ROOT/'Build'))
    from assemble import linked, safe_output
    out = safe_output(args.output)
    configured = (ROOT/json.loads((ROOT/'development-workdir.json').read_text())['directory']/'build').resolve()
    require(out.is_relative_to(configured) and not out.exists(), 'Choose a fresh configured external build output')
    require(not any(linked(p) for p in (args.model, *args.model.absolute().parents)), 'Linked input refused')
    before = args.model.read_bytes()
    layout = json.loads(LAYOUT.read_text())
    require(sha((ROOT/layout['label_texture']).read_bytes()) == layout['label_texture_sha256'],
            'Label artwork changed; review the panel-to-grid mapping')
    from cockpit_radios import animate, strip
    connectors, measurements = build(original(strip(before), layout), layout)
    candidate = animate(connectors)
    out.mkdir(parents=True)
    (out/'cockpit_AH-6L.edm').write_bytes(candidate)
    (out/'BreakerPanelData.lua').write_text(runtime_lua(layout), encoding='utf-8', newline='\n')
    receipt = {'schema': 1, 'baseline_sha256': layout['baseline_edm_sha256'], 'input_sha256': sha(before),
               'candidate_sha256': sha(candidate), 'layout_sha256': sha(LAYOUT.read_bytes()), 'measurements': measurements,
               'original_render_lights_materials_bytes_unchanged': True, 'native_picking_acceptance': 'pending'}
    (out/'receipt.json').write_text(json.dumps(receipt, indent=2)+'\n', encoding='utf-8')
    require(args.model.read_bytes() == before, 'Input changed during generation')
    print(f'Generated {len(measurements)} measured click-only connectors; native picking remains untested: {out}')


if __name__ == '__main__':
    main()
