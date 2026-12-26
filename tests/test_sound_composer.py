"""Offline sound library and standalone composer build checks."""
import base64
import importlib.util
import json
from pathlib import Path
import re
import sys
import tempfile
import unittest
from unittest.mock import patch
import wave

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT/'Build'))
import sound_composer as composer


class SoundComposerChecks(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.bank = composer.catalogue()

    def test_selected_definitions_have_separate_gains_and_shared_pcm(self):
        selected = json.loads((ROOT/'Build/runtime.json').read_text())['files']
        channels = self.bank['channels']
        self.assertEqual({'Sounds/sdef/AH6L_'+key+'.sdef' for key in channels},
                         {p for p in selected if p.endswith('.sdef')} - {'Sounds/sdef/AH6L_NONE.sdef'})
        self.assertEqual(channels['EngineTV3117R']['gain'], channels['EngineTV3117L']['gain'])
        self.assertEqual(channels['EngineTV3117InR']['pitch'], 1.122)
        self.assertEqual(channels['GripOpen']['gain'], .65)
        self.assertEqual(channels['RotorThumpInt']['sample'], channels['BuffetHub']['sample'])
        self.assertNotEqual(channels['RotorThumpInt']['gain'], channels['BuffetHub']['gain'])
        self.assertEqual({c['sample'] for c in channels.values()}, set(self.bank['samples']))
        for key, sample in self.bank['samples'].items():
            with wave.open(str(ROOT/'Sounds/Effects'/f'AH6L_{key}.wav')) as wav:
                self.assertEqual(sample['channels'], wav.getnchannels())
                self.assertEqual(sample['rate'], wav.getframerate())
                self.assertEqual(sample['frames'], wav.getnframes())
                self.assertTrue(base64.b64decode(sample['pcm']) == wav.readframes(wav.getnframes()), key)

    def test_standalone_page_embeds_data_and_has_unique_control_ids(self):
        parent = composer.output_root()/'tests'
        parent.mkdir(exist_ok=True, parents=True)
        # Exercise the template with a small fixture instead of copying all audio.
        fixture = {'channels': {}, 'samples': {}, 'fingerprint': 'test'}
        with tempfile.TemporaryDirectory(dir=parent) as folder, \
                patch.object(composer, 'output_root', return_value=Path(folder)), \
                patch.object(composer, 'catalogue', return_value=fixture), \
                patch.object(composer, 'listening_presets', return_value={}):
            composer.main()
            html = (Path(folder)/'sound_composer/AH-6L Sound Composer.html').read_text(encoding='utf-8')
        ids = re.findall(r'\bid="([^"]+)"', html.partition('<script>')[0])
        self.assertEqual(len(ids), len(set(ids)))
        self.assertIn('const bank = {"channels":{},"samples":{},"fingerprint":"test","presets":{}};', html)
        self.assertNotRegex(html, r'/\* (?:sounds|\w+\.(?:js|css)) \*/')
        self.assertNotRegex(html, r'<(?:script|link|audio)\b[^>]*(?:src|href)=')

    @unittest.skipUnless(importlib.util.find_spec('lupa'), 'Composer presets require lupa.lua51')
    def test_paired_flight_presets_follow_active_sounder_sources(self):
        presets = composer.listening_presets(self.bank['channels'])
        engine = {'CoreWhine', 'Burn', 'GasFlow', 'Turbine'}
        engine |= {name+'Scatter' for name in engine}
        rotor = {'RotorThumpInt', 'RotorSlapInt', 'ForwardDisc', 'TailRotor', 'RotorWhistleInt'}
        local = {'Accessory', 'DriveWhine', 'GearMesh', 'Inverter', 'RotorFrame'}
        open_only = {'OpenDisc', 'OpenRumble', 'OpenThump', 'OpenSlap', 'OpenTail'}
        self.assertEqual(len(presets), 15)
        for key, scene in presets.items():
            with self.subTest(scene=key):
                tracks = scene['tracks']
                expected = engine | rotor
                cabin = scene['view'] != 'outside'
                if cabin:
                    expected |= local
                if scene['view'] == 'open':
                    expected |= open_only
                if scene['phase'] in ('hover', 'cruise', 'loaded'):
                    expected.add('BladeWashInt')
                    if scene['view'] == 'open':
                        expected.add('OpenWash')
                if scene['phase'] == 'loaded':
                    expected |= {'BuffetHub', 'BuffetSlap'}
                    if cabin:
                        expected |= {'CabinBuffetDisc', 'CabinBuffetRumble',
                                     'CabinBuffetSlap', 'CabinBuffetThump'}
                if scene['phase'] == 'startup':
                    expected |= {'LightOff', 'StarterMotor', 'CoreSweep'}
                    if cabin:
                        expected |= {'Contactor', 'Toggle', 'StarterRelay', 'Igniter', 'GripOpen', 'CutoffLock'}
                        self.assertEqual([e['start'] for e in tracks['StarterRelay']], [2, 33])
                        self.assertEqual(tracks['CutoffLock'][0]['start'], tracks['LightOff'][0]['start'])
                        ticks = tracks['Igniter']
                        self.assertEqual([e['start'] for e in ticks], [i/5 for i in range(10, 38, 2)])
                        for e in ticks:
                            self.assertEqual((e['level'], e['filtered'], e['duration']), (1, 0, 0))
                        self.assertEqual(self.bank['channels']['Igniter']['gain'], 1)
                        self.assertNotIn('Igniter', scene['curves'])
                        self.assertEqual(ticks[0]['start'], tracks['StarterMotor'][0]['start'])
                        self.assertAlmostEqual(ticks[-1]['start'] + .4, tracks['LightOff'][0]['start'])
                        self.assertGreater(tracks['StarterMotor'][0]['duration'], len(ticks)*.4)
                    self.assertEqual(len(tracks['LightOff']), 1)
                    self.assertLess(tracks['LightOff'][0]['start'], tracks['Turbine'][0]['start'])
                    curves = scene['curves']
                    for name, curve in curves.items():
                        self.assertEqual(len(curve), round(tracks[name][0]['duration']*20))
                        self.assertTrue(tracks[name][0]['automated'])
                    for left, right in [('Turbine', 'TurbineScatter'), ('RotorThumpInt', 'ForwardDisc')]:
                        self.assertEqual([x[2] for x in curves[left]], [x[2] for x in curves[right]])
                    self.assertAlmostEqual(curves['CoreWhine'][-1][2], 1.525)
                self.assertEqual(set(tracks), expected)
                self.assertEqual(tracks['RotorThumpInt'][0]['filtered'] > 0, scene['view']=='closed')
                if scene['view']=='closed':
                    self.assertEqual(tracks['RotorThumpInt'][0]['level'], 0)
                    self.assertGreater(tracks['CoreWhine'][0]['level'], 0)
