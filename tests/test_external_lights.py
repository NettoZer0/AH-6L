"""Pinned light-only asset tuning and actual Lua controls; not visual acceptance."""
import copy
import importlib.util
import json
import math
import os
from pathlib import Path
import re
import shutil
import struct
import subprocess
import unittest

ROOT = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location('exterior_lights', ROOT/'Assets/Tools/exterior_lights.py')
builder = importlib.util.module_from_spec(spec)
spec.loader.exec_module(builder)


class ExternalLightChecks(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.layout = json.loads(builder.LAYOUT.read_text())
        cls.current = (ROOT/cls.layout['model']).read_bytes()
        cls.base = builder.original(cls.current, cls.layout)
        cls.tuned = builder.strip_glow(cls.current, cls.layout)
        cls.landing_layout = copy.deepcopy(cls.layout)
        del cls.landing_layout['belly_spot']
        cls.landing_layout['lights'][1]['distance'][1] = .6
        cls.landing_layout['lights'][2]['distance'][1] = .4
        cls.landing_tuned = builder.strip_glow(builder.build(cls.base, cls.landing_layout), cls.landing_layout)

    def test_selected_model_is_exact_bounded_candidate(self):
        self.assertEqual(builder.sha(self.base), self.layout['baseline_sha256'])
        self.assertEqual(self.current, builder.build(self.base, self.layout))
        self.assertEqual(self.current, builder.build(self.current, self.layout))
        cursor = 0
        edits = builder.edits(self.base, self.layout)
        self.assertEqual(len(edits), 20)
        for offset, old, new in edits:
            self.assertEqual(self.tuned[cursor:offset], self.base[cursor:offset])
            self.assertEqual(self.base[offset:offset+len(old)], old)
            self.assertEqual(self.tuned[offset:offset+len(new)], new)
            cursor = offset+len(new)
        self.assertEqual(self.tuned[cursor:], self.base[cursor:], 'Rejoining the lens draws must recover every inherited byte')

    def test_unchanged_positions_and_independent_beacon_channels(self):
        rows = {r['name']: r for r in builder.inventory(self.tuned)}
        self.assertEqual(rows['Tail strobe']['argument'], 191)
        self.assertEqual(rows['Bottom strobe']['argument'], 192)
        self.assertEqual(rows['Landing Light']['argument'], 208)
        self.assertEqual(rows['Landing Light']['distance'], 120)
        for name in ('Left Nav', 'Nav right', 'Tail Nav'):
            self.assertEqual(rows[name]['argument'], 190)
            self.assertAlmostEqual(rows[name]['brightness'], .25)
            self.assertAlmostEqual(rows[name]['distance'], .6)
        for row in self.layout['lights']:
            self.assertEqual(rows[row['name']]['node'], row['node'])
        for offset, peak in ((4217, 160), (5091, 480), (6402, 800)):
            self.assertEqual(struct.unpack_from('<f', self.tuned, offset+36)[0], peak)

    def test_nav_emission_only_targets_the_three_small_lens_meshes(self):
        for start, material in ((15093936, 6), (15108040, 8), (15161017, 11)):
            self.assertEqual(struct.unpack_from('<I', self.base, start+20)[0], material)
            count, stride = struct.unpack_from('<II', self.base, start+36)
            points = [struct.unpack_from('<3f', self.base, start+44+4*stride*i) for i in range(count)]
            self.assertLess(max(max(axis)-min(axis) for axis in zip(*points)), .035)

    def test_landing_record_preserved_and_nav_spill_limited(self):
        row = builder.inventory(self.base)[0]
        start, end = row['body'], builder.inventory(self.base)[1]['body']-len('Tail strobe')-8
        expected = bytearray(self.base[start:end])
        struct.pack_into('<f', expected, 85, 1.2086882591247559)
        struct.pack_into('<f', expected, 121, 120)
        self.assertEqual(self.tuned[start:end], expected, 'Preserve entire accepted landing record')
        for row in builder.inventory(self.tuned)[3:]:
            self.assertLessEqual(row['distance'], .61)
            self.assertLess(row['brightness'], .5)

    def test_belly_spot_matches_exporter_and_preserves_prior_trials(self):
        # Full EDM offset. Reference light exported independently with EDM v10,
        # remapping only its string pool indices and transform reference.
        body = 93326
        record = self.current[body:body+150]
        self.assertEqual(builder.sha(record), 'b29987ec4cb19c87c88aff804dd956d057c1524135706562fcd59676614492ef')
        self.assertEqual(record[24], 1)
        self.assertEqual(struct.unpack_from('<f', record, 133)[0], 0)
        prior = bytearray(self.current)
        prior[body+24] = 0
        struct.pack_into('<If', prior, body+93, 75, 0)
        struct.pack_into('<If', prior, body+105, 76, 0)
        struct.pack_into('<f', prior, body+133, 1)
        self.assertEqual(builder.sha(prior), self.layout['ground_trial_sha256'])
        self.assertEqual(builder.build(bytes(prior), self.layout), self.current)
        # Only two ranges changed between the landing trial and the omni trial.
        for offset, before, after in ((93276, .6, 3.5), (93447, .4, 4.5)):
            self.assertEqual(struct.unpack_from('<f', prior, offset)[0], after)
            struct.pack_into('<f', prior, offset, before)
        self.assertEqual(builder.sha(prior), self.layout['landing_trial_sha256'])
        self.assertEqual(builder.build(bytes(prior), self.layout), self.current)
        self.assertEqual(builder.strip_glow(bytes(prior), self.layout), self.landing_tuned)

    def test_red_strobe_ranges_cover_ground_beyond_the_skids(self):
        # Approximate parked ground plane using the gear heights in AH-6L.lua.
        # Geometric reach only; DCS determines falloff, occlusion and visibility.
        tail, belly = builder.inventory(self.tuned)[1:3]
        axis = struct.unpack_from('<3d', self.tuned, 63543+2*164+36)
        outer = struct.unpack_from('<f', self.tuned, belly['body']+97)[0]/2
        inner = struct.unpack_from('<f', self.tuned, belly['body']+109)[0]/2
        self.assertTrue(0 < inner < outer < math.pi/2)
        # Even the upper edge of the cone stays below the fixture plane.
        self.assertLess(math.acos(-axis[1])+outer, math.pi/2)
        for light, probes in ((tail, [(-4.8, -1.78, 1.5)]),
                              (belly, [(4, -1.78, 0), (1, -1.78, -2.5), (1, -1.78, 2.5)])):
            self.assertEqual(struct.unpack_from('<3f', self.tuned, light['body']+37), (1, 0, 0))
            self.assertAlmostEqual(light['brightness'], .45)
            origin = self.layout['lights'][light['node']-195]['position']
            for point in probes:
                self.assertLess(math.dist(origin, point), light['distance'])
                if light is belly:
                    direction = [(v-o)/math.dist(origin, point) for v, o in zip(point, origin)]
                    self.assertGreater(sum(a*b for a, b in zip(axis, direction)), math.cos(outer))

    def test_beacons_reassign_only_existing_lens_faces_and_follow_their_own_argument(self):
        # Decode the actual candidate, independently of the writer's inverse.
        pool, raw = builder.augmented_pool(self.base)
        sprites, records = builder.light_sprites.additions(pool, self.layout)
        material = builder.MATERIAL_END+len(raw)-1353+len(sprites)
        added = len(raw)-1353+len(sprites)+3*437+345
        draw = len(self.current)-len(records)-158-(44+267*60+9+494*6)-2*(44+81*60+9+234)
        for i, (source, vertex, indices, slot, control, wall, cap) in enumerate((
                (16789406, 16789550, 17683670, 8, 210, 4623, 4935),
                (17786507, 17786551, 18602191, 0, 0, 13880, 14192))):
            self.assertEqual(struct.unpack_from('<3f', self.current, material+377), (1, 0, 0))
            self.assertEqual(struct.unpack_from('<4Idfdf', self.current, material+397),
                             (38, 39, 191+i, 2, 0, 0, 1, 1440))
            self.assertEqual(struct.unpack_from('<I', self.base, source+28+slot*12)[0], control)
            self.assertEqual(struct.unpack_from('<11I', self.current, draw),
                             (79, 0, 0, 0, 0, 22+i, 1, control, 0xffffffff, 81, 15))
            first = draw+44
            local_indices = first+81*60
            self.assertEqual(struct.unpack_from('<BII', self.current, local_indices), (0, 234, 5))
            count = struct.unpack_from('<I', self.base, indices+1)[0]
            old = struct.unpack_from(f'<{count}H', self.base, indices+9)
            moved = old[wall*3:(wall+52)*3]+old[cap*3:(cap+26)*3]
            remaining = old[:wall*3]+old[(wall+52)*3:cap*3]+old[(cap+26)*3:]
            if i == 1:  # The nose lens precedes the belly beacon in this same draw.
                remaining = remaining[:8442*3]+remaining[8936*3:]
            self.assertEqual(struct.unpack_from('<BII', self.current, indices+added), (1, len(remaining), 5))
            self.assertEqual(struct.unpack_from(f'<{len(remaining)}H', self.current, indices+added+9), remaining)
            for j, original in enumerate(moved):
                local = self.current[local_indices+9+j]
                self.assertLess(local, 81)
                a, b = vertex+60*original, first+60*local
                self.assertEqual(struct.unpack_from('<f', self.base, a+12)[0], slot)
                self.assertEqual(self.current[b:b+60], self.base[a:a+12]+bytes(4)+self.base[a+16:a+60])
            added -= 234*2
            material += 437
            draw = local_indices+9+234

    def test_landing_lens_reuses_only_the_curved_glass_and_tracks_the_beam(self):
        pool, raw = builder.augmented_pool(self.base)
        materials, records = builder.light_sprites.additions(pool, self.layout)
        lens = builder.MATERIAL_END+len(raw)-1353+len(materials)+2*437
        color = struct.unpack_from('<3f', self.current, lens+377)
        for value, expected in zip(color, (1, .78, .53)):
            self.assertAlmostEqual(value, expected)
        self.assertEqual(struct.unpack_from('<4Idfdf', self.current, lens+397),
                         (38, 39, 208, 2, 0, 0, 1, 1200))
        # Read the actual extra draw. Its 267 vertices require 16-bit indices.
        first = len(self.current)-158-len(records)-(44+267*60+9+494*6)
        self.assertEqual(struct.unpack_from('<11I', self.current, first),
                         (79, 0, 0, 0, 0, 24, 1, 0, 0xffffffff, 267, 15))
        verts = first+44
        indices = verts+267*60
        self.assertEqual(self.current[verts:indices], self.base[17786551+8514*60:17786551+8781*60])
        self.assertEqual(struct.unpack_from('<BII', self.current, indices), (1, 494*3, 5))
        moved = struct.unpack_from('<1482H', self.current, indices+9)
        self.assertEqual(set(moved), set(range(267)))
        self.assertEqual(tuple(i+8514 for i in moved), struct.unpack_from('<1482H', self.base, 18602191+9+8442*6))
        center = struct.unpack_from('<3f', self.current, verts+(8600-8514)*60)
        self.assertEqual(list(center), self.layout['lights'][0]['position'])
        # Inspect the actual one-sided sprite and its independently switched material.
        mat, draw = builder.light_sprites.landing_spot(pool, self.layout, 25)
        self.assertEqual(self.current[lens+437:lens+437+345], mat)
        self.assertEqual(self.current[-158:], draw)
        self.assertEqual(struct.unpack_from('<IIdfdf', mat, len(mat)-32), (208, 2, 0, 0, 1, 3000))
        cone = struct.unpack_from('<3f', mat, mat.index(struct.pack('<I', pool.index('coneSetup')))+4)
        self.assertAlmostEqual(cone[0], math.cos(math.radians(16)))
        self.assertAlmostEqual(cone[1], math.cos(math.radians(40)))
        self.assertEqual(cone[2], 0)
        self.assertEqual(struct.unpack_from('<3d4f', draw, 25+56), (*center, .5, 1, .75, 0))
        self.assertEqual(draw[-13], 0)
        direction = struct.unpack_from('<3f', draw, len(draw)-12)
        beam = struct.unpack_from('<3d', self.tuned, 63543+36)
        self.assertLess(math.dist(direction, beam), 1e-6)

    def test_directional_glow_matches_exporter_fixture(self):
        # Standalone project lamp exported with the same EDM v10 writer as the omni fixtures.
        pool = ['model::RootNode','model::Property<unsigned int>','__VERSION__','BLENDING',
                'DEPTH_BIAS','VERTEX_FORMAT','TEXTURE_COORDINATES_CHANNELS','MATERIAL_NAME',
                'fake_spot_lights2_wdir','NAME','','SHADOWS','TEXTURES','ah6l_lamp_glow','UNIFORMS',
                'model::Property<float>','shiftToCamera','maxDistance','minSizeInPixels',
                'model::Property<osg::Vec3f>','coneSetup','ANIMATED_UNIFORMS',
                'model::AnimatedProperty<float>','luminance','model::Node','RENDER_NODES',
                'model::FakeSpotLightsNode','']
        mat, draw = builder.light_sprites.landing_spot(pool, self.layout, 0)
        self.assertEqual(builder.sha(mat), 'f28fa588aac3044f1838b01d6639a56223a5e44105adf8b2a45de1c0048cdd2a')
        self.assertEqual(builder.sha(draw), '687fed86445d8d0f991d9653c9c2ecf3582c79521533dd7f086cde8b6593f5ba')

    def test_fake_source_records_match_pinned_exporter_serialization(self):
        # Hashes of project-owned one-lamp output from pinned exporter
        # 8562a71d07707a3194ddee4ad1fcf8e4a44ab50b, EDM v10; no binary dependency.
        sprites = builder.light_sprites
        pool = ['model::RootNode','model::Property<unsigned int>','__VERSION__','BLENDING',
                'DEPTH_BIAS','VERTEX_FORMAT','TEXTURE_COORDINATES_CHANNELS','MATERIAL_NAME',
                'fake_omni_lights2','NAME','','SHADOWS','TEXTURES','ah6l_lamp_glow','UNIFORMS',
                'model::Property<float>','shiftToCamera','model::Property<osg::Vec3f>',
                'sizeFactors','ANIMATED_UNIFORMS','model::AnimatedProperty<float>',
                'luminance','model::Node','RENDER_NODES','model::FakeOmniLightsNode','']
        material = sprites.material(pool, 190, 4, 3, 5000, 0)
        self.assertEqual(builder.sha(material), 'feeeed8bf8204a3741470b74edbbaa98eccdb34aacfd42d5f2dd641977f3573b')
        record = sprites.render_record(pool, 'AH6L_source_probe', 0,
                                       [((-.48,-.49,.64),(0,0),(1,1),.08)])
        self.assertEqual(builder.sha(record), '1b8a3be2f7d950bff4a7d18ef4671ecb00bb958c7253302ac02833cfa2202140')

    def test_glow_uses_existing_outputs_and_fixture_positions_without_real_emitters(self):
        glow = self.layout['source_glow']
        self.assertTrue(-.05 <= glow['shift_to_camera'] < 0, 'Keep depth bias small and toward the viewer')
        self.assertEqual([g['min_pixels'] for g in glow['groups']], [9, 16, 16])
        self.assertEqual([g['argument'] for g in glow['groups']], [190,191,192])
        nodes = [l['node'] for g in glow['groups'] for l in g['lights']]
        self.assertEqual(sorted(nodes), [196,197,198,199,200])
        pool, raw = builder.augmented_pool(self.base)
        materials, records = builder.light_sprites.additions(pool, self.layout)
        self.assertEqual(self.current[-158-len(records):-158], records)
        shift = 9+len(raw)-builder.POOL_END
        self.assertEqual(struct.unpack_from('<I', self.current, builder.MATERIAL_COUNT+shift)[0], 26)
        self.assertEqual(struct.unpack_from('<I', self.current, builder.RENDER_COUNT+shift+len(materials)+3*437+345)[0], 54)
        self.assertEqual(len(builder.inventory(self.tuned)), 6)

    def test_procedural_glow_texture_is_selected_and_has_clear_borders(self):
        data = builder.light_sprites.texture()
        self.assertEqual((ROOT/self.layout['source_glow']['texture_path']).read_bytes(), data)
        self.assertEqual(data[:4], b'DDS ')
        self.assertEqual(struct.unpack_from('<II', data, 12), (64,256))
        self.assertEqual(len(data), 128+256*64*4)
        for cell in range(4):
            for i in range(64):
                for x, y in ((i, 0), (i, 63), (0, i), (63, i)):
                    self.assertEqual(data[128+4*(256*y+64*cell+x)+3], 0)
            for dx in range(-5, 6):
                self.assertEqual(data[128+4*(256*32+64*cell+32+dx)+3], 255)
        runtime = json.loads((ROOT/'Build/runtime.json').read_text())['files']
        self.assertIn(self.layout['source_glow']['texture_path'], runtime)

    def test_previous_trial_is_recoverable_without_accepting_arbitrary_tuning(self):
        data = bytearray(self.base)
        old = self.layout['previous_candidate']
        for i, row in enumerate(builder.inventory(self.base)):
            struct.pack_into('<I', data, row['body']+57, old['arguments'][i])
            struct.pack_into('<f', data, row['body']+85, old['brightness'][i])
            struct.pack_into('<f', data, row['body']+121, old['distance'][i])
        for lens in self.layout['nav_lenses']:
            struct.pack_into('<f', data, lens['offset']+36, old['nav_emissive_peak'])
        self.assertEqual(builder.sha(data), old['sha256'])
        self.assertEqual(builder.original(bytes(data), self.layout), self.base)

    def test_beacon_core_and_red_fringe_are_separate_from_unchanged_nav_pixels(self):
        glow = self.layout['source_glow']
        self.assertEqual(glow['atlas_cells'], 4)
        self.assertEqual([[l['cell'] for l in g['lights']] for g in glow['groups']],
                         [[2, 1, 0], [3], [3]])
        data = builder.light_sprites.texture(4)
        prior = builder.light_sprites.texture(3)
        self.assertEqual(builder.sha(prior), 'b2b891b69850bc2dae3034d1352ec53e4257d592f3155e0bac0c516ee5a150c1')
        for y in range(64):
            self.assertEqual(data[128+y*1024:128+y*1024+768], prior[128+y*768:128+(y+1)*768])
        center = 128+4*(256*32+64*3+32)
        self.assertEqual(tuple(data[center:center+4]), (255, 164, 88, 255))
        self.assertEqual(tuple(data[center+64:center+67]), (255, 24, 12))
        self.assertTrue(0 < data[center+67] < 255)

    def test_only_eight_nav_values_changed_since_accepted_beacon_trial(self):
        # Independent offsets in the accepted position-light EDM before adding the nose lens.
        # Restoring these fields must recover the entire tested beacon model.
        previous = copy.deepcopy(self.landing_layout)
        del previous['landing_lens']
        prior = bytearray(builder.build(self.base, previous))
        self.assertEqual(builder.sha(prior), self.layout['position_trial_sha256'])
        self.assertEqual(builder.original(bytes(prior), self.layout), self.base)
        self.assertEqual(builder.strip_glow(bytes(prior), self.layout), self.landing_tuned)
        for offset, before, after in (
                (4349, 40, 160), (5223, 160, 480), (6534, 160, 800),
                (9434, 6, 9), (9490, 40, 480),
                (21983416, .21, .24), (21983464, .21, .24), (21983512, .21, .24)):
            self.assertEqual(prior[offset:offset+4], struct.pack('<f', after))
            struct.pack_into('<f', prior, offset, before)
        self.assertEqual(builder.sha(prior), self.layout['beacon_trial_sha256'])
        self.assertEqual(builder.original(bytes(prior), self.layout), self.base)
        self.assertEqual(builder.sha(builder.light_sprites.texture()),
                         '206ab39eabe7f6c244baaa9edf8b582890f3b942b1ed121d40cd4929605ff72e')

    def test_lens_trials_recover_and_retain_point_lights(self):
        previous = copy.deepcopy(self.landing_layout)
        del previous['landing_lens']
        for lens, peak in zip(previous['nav_lenses'], (40, 160, 160)):
            lens['peak'][1] = peak
        previous['source_glow']['atlas_cells'] = 3
        nav, top, belly = previous['source_glow']['groups']
        nav.update(luminance=40, min_pixels=6, size=.14)
        previous['beacon_emissive_peak'] = 360
        for beacon in (top, belly):
            beacon['lights'][0]['cell'] = 0
            beacon.update(luminance=320, min_pixels=12, size=.18)
        prior = builder.build(self.base, previous)
        self.assertEqual(builder.sha(prior), self.layout['zoom_trial_sha256'])
        self.assertEqual(builder.original(prior, self.layout), self.base)
        old = builder.strip_glow(prior, self.layout)
        self.assertEqual(old[builder.MATERIAL_END:], self.landing_tuned[builder.MATERIAL_END:])
        # Compare projected widths before scattering at two image scales.
        def width(group, pixels_per_metre):
            return max(group['min_pixels'], 2*group['size']*pixels_per_metre)
        current, *beacons = self.layout['source_glow']['groups']
        self.assertGreater(width(current, 10), width(nav, 10))
        self.assertGreater(width(current, 100), width(nav, 100))
        for group in beacons:
            self.assertGreater(group['luminance'], top['luminance'])
            for scale in (10, 100):
                self.assertGreater(width(group, scale), width(top, scale))
        for lens in previous['nav_lenses']:
            lens['peak'][1] = 40
        previous['beacon_emissive_peak'] = 90
        nav['size'] = .08
        for beacon in (top, belly):
            beacon.update(luminance=80, min_pixels=8, size=.12)
        prior = builder.build(self.base, previous)
        self.assertEqual(builder.sha(prior), self.layout['first_lens_sha256'])
        self.assertEqual(builder.original(prior, self.layout), self.base)

    def test_unreviewed_model_and_nonlight_changes_are_refused(self):
        for offset in (400, 63579, 91180, 17700000, len(self.current)-900, len(self.current)-1):
            changed = bytearray(self.current);changed[offset] ^= 1
            with self.assertRaises((ValueError, AssertionError)):
                builder.build(bytes(changed), self.layout)
        with self.assertRaises(ValueError):
            builder.build(self.current[:-1], self.layout)

    def test_strobe_group_is_append_only_and_real_breaker_is_connected(self):
        source = (ROOT/'Source/FlightModel/Systems/ElectricalLoads.h').read_text()
        names = re.findall(r'\{"([A-Z0-9_]+)"', source)
        self.assertEqual(len(names), 34)
        self.assertEqual(names[30:], ['STARTER', 'GENERATOR', 'INVERTER', 'STROBE'])
        panel = json.loads((ROOT/'Assets/Source/BreakerPanel/layout.json').read_text())
        self.assertEqual(panel['panels']['MAIN'][1][5]['group'], 'STROBE')

    def test_all_external_outputs_are_replicated_and_keep_ai_flash_definitions(self):
        source = (ROOT/'AH-6L.lua').read_text()
        network = source.split('net_animation = {', 1)[1].split('}', 1)[0]
        for argument in (190, 191, 192, 201, 208):
            self.assertRegex(network, rf'\b{argument}\b')
        for argument in (191, 192):
            self.assertIn(f'argument = {argument}, period = 0.8, flash_time = 0.1', source)

    def test_actual_lua_switches_and_profiles(self):
        lua = os.environ.get('AH6L_TEST_LUA') or next(
            (p for name in ('lua5.1', 'luajit', 'lua') if (p := shutil.which(name))), None)
        if lua:
            subprocess.run([lua, 'tests/external_lights_tests.lua'], cwd=ROOT, check=True)
        elif importlib.util.find_spec('lupa'):
            from lupa.lua51 import LuaRuntime
            runtime = LuaRuntime()
            runtime.globals().AH6L_TEST_ROOT = ROOT.as_posix()+'/'
            runtime.execute((ROOT/'tests/external_lights_tests.lua').read_text())
        else:
            self.skipTest('Install Lua 5.1/LuaJIT or optional lupa for lighting tests')


if __name__ == '__main__':
    unittest.main()
