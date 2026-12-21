"""Cabin state and audio callbacks. Actual playback requires a DCS listening test."""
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
import wave

ROOT = Path(__file__).resolve().parents[1]


class CabinTests(unittest.TestCase):
    def test_shared_canopy_argument(self):
        aircraft = (ROOT/'AH-6L.lua').read_text(encoding='utf-8')
        panel = (ROOT/'Cockpit/Scripts/mainpanel_init.lua').read_text(encoding='utf-8')
        crew = aircraft.split('crew_members', 1)[1].split('fires_pos', 1)[0]
        seats = re.split(r'(?m)^\s*\[[12]\]\s*=', crew)[1:]
        self.assertEqual(len(seats), 2)
        for seat in seats:
            self.assertRegex(seat, r'(?m)^\s*canopy_arg\s*=\s*38,')
        self.assertRegex(panel, r'(?m)^\s*external_model_canopy_arg\s*=\s*38\b')
        self.assertRegex(aircraft, r'id\s*=\s*"DoorsOn"[^}]*defValue\s*=\s*false[^}]*arg\s*=\s*1003\b')

    def test_cabin_assets(self):
        runtime = set(json.loads((ROOT/'Build/runtime.json').read_text())['files'])
        self.assertIn('Cockpit/Scripts/Systems/CabinAlerts.lua', runtime)
        self.assertIn('Cockpit/Scripts/Systems/SwitchClicks.lua', runtime)
        self.assertIn('gain = 0.64', (ROOT/'Sounds/sdef/AH6L_Contactor.sdef').read_text())
        for suffix in ('Accessory','Burn','Contactor','CoreSweep','CoreWhine','DriveWhine','GasFlow','GearMesh','Igniter','Inverter','LightOff',
                       'Pump','StarterMotor','StarterRelay','Turbine','EngineWarning'):
            name = 'AH6L_'+suffix
            sdef, pcm = 'Sounds/sdef/'+name+'.sdef', 'Sounds/Effects/'+name+'.wav'
            self.assertTrue({sdef, pcm} <= runtime)
            effect = name+'.wav' if suffix == 'EngineWarning' else name
            self.assertIn('wave = "Effects/'+effect+'"', (ROOT/sdef).read_text())
            with wave.open(str(ROOT/pcm), 'rb') as sound:
                self.assertEqual((sound.getnchannels(), sound.getsampwidth()), (1, 2))
                self.assertGreater(sound.getnframes(), 0)
                if suffix != 'EngineWarning':
                    self.assertEqual(sound.getframerate(), 48000)
                    data = sound.readframes(sound.getnframes())
                    self.assertTrue(any(data))
                    self.assertLess(abs(int.from_bytes(data[:2],'little',signed=True) -
                                        int.from_bytes(data[-2:],'little',signed=True)), 32)
                    if suffix == 'Igniter':
                        # Keep the exciter well below the starter, without sharp impulses.
                        pulse = struct.unpack(f'<{len(data)//2}h', data)
                        self.assertLess(max(map(abs, pulse)), 330)
                        self.assertLess(max(abs(b-a) for a, b in zip(pulse, pulse[1:])), 50)

    def test_sound_inventory(self):
        runtime = set(json.loads((ROOT/'Build/runtime.json').read_text())['files'])
        files = {p.relative_to(ROOT).as_posix() for folder in ('sdef', 'Effects')
                 for p in (ROOT/'Sounds'/folder).rglob('*') if p.is_file()}
        self.assertEqual(files, {n for n in runtime if n.startswith(('Sounds/sdef/', 'Sounds/Effects/'))})
        waves = set()
        for name in sorted(n for n in files if n.endswith('.sdef')):
            text = (ROOT/name).read_text()
            for parent in re.findall(r'(?m)^\s*inherit\s*=\s*"([^"]+)"', text):
                self.assertIn(f'Sounds/sdef/{parent}.sdef', files, name)
            wave = re.search(r'(?m)^\s*wave\s*=\s*"([^"]+)"', text)
            self.assertIsNotNone(wave, name)
            effect = 'Sounds/' + wave.group(1)
            waves.add(effect if Path(effect).suffix else effect + '.wav')
        self.assertEqual(waves, {n for n in files if n.startswith('Sounds/Effects/')})
        aircraft = (ROOT/'AH-6L.lua').read_text(encoding='utf-8')
        self.assertEqual(re.findall(r'(?m)^\s*sound_name\s*=\s*"([^"]+)"', aircraft), ['AH6L_NONE'] * 2)
        self.assertIn('Sounds/sdef/AH6L_NONE.sdef', files)

    def test_core_sweep_separated_from_running_loop(self):
        # Measure the orders that would otherwise shift to 8.9, 14.6 and
        # 17.8 kHz at idle. Use one second so integer frequencies align.
        def amplitude(name, hz):
            with wave.open(str(ROOT/'Sounds/Effects'/f'AH6L_{name}.wav'), 'rb') as sound:
                rate = sound.getframerate()
                samples = struct.unpack(f'<{rate}h', sound.readframes(rate))
            step = 2 * math.pi * hz / rate
            real = sum(v * math.cos(step*i) for i, v in enumerate(samples))
            imag = sum(v * math.sin(step*i) for i, v in enumerate(samples))
            return 2 * math.hypot(real, imag) / (rate * 32768)

        self.assertGreater(amplitude('CoreSweep', 5832), .05)
        self.assertGreater(amplitude('Turbine', 584), .05)
        self.assertGreater(amplitude('Turbine', 3504), .005)
        self.assertGreater(amplitude('GearMesh', 408), .08)
        self.assertGreater(amplitude('Accessory', 538), .05)
        for hz in (5832, 9594, 11664):
            self.assertLess(amplitude('CoreWhine', hz), .0001)
            self.assertLess(amplitude('Turbine', hz), .0001)
            self.assertLess(amplitude('GearMesh', hz), .0001)
            self.assertLess(amplitude('Accessory', hz), .0001)

    def test_avionics_door_fit_and_alerts(self):
        self.run_lua('cabin_tests.lua')

    def test_engine_sounder(self):
        self.run_lua('cabin_sounder_tests.lua')

    def run_lua(self, name):
        lua = os.environ.get('AH6L_TEST_LUA') or next(
            (p for name in ('lua5.1', 'luajit', 'lua') if (p := shutil.which(name))), None)
        if lua:
            subprocess.run([lua, 'tests/'+name], cwd=ROOT, check=True)
        elif importlib.util.find_spec('lupa'):
            from lupa.lua51 import LuaRuntime
            runtime = LuaRuntime()
            runtime.globals().AH6L_TEST_ROOT = ROOT.as_posix()+'/'
            runtime.execute((ROOT/'tests'/name).read_text())
        else:
            self.skipTest('Install Lua 5.1/LuaJIT or optional lupa for cabin tests')
