"""Cabin state and audio callbacks. Actual playback requires a DCS listening test."""
import hashlib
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
        self.assertIn('Cockpit/Scripts/Systems/ThrottleAudio.lua', runtime)
        click_gains = {'Contactor': .904, 'Toggle': .8193, 'ToggleDown': .8193, 'CautionTest': 1.4125,
                       'CutoffOpen': 1.1381, 'CutoffLock': 1.1914,
                       'GripOpen': .65, 'GripClose': .65, 'GripStop': .85,
                       'ReignTest': .82, 'ReignReturn': .69, 'ReignTicks': 1.0}
        for name, gain in click_gains.items():
            definition = (ROOT/'Sounds/sdef'/f'AH6L_{name}.sdef').read_text()
            self.assertIn(f'gain = {gain}', definition.splitlines(), name)
        for suffix in ('Accessory','Burn','Contactor','CoreSweep','CoreWhine','DriveWhine','Flame','GearMesh','Inverter','LightOff',
                         'Toggle','ToggleDown','CautionTest','CutoffOpen','CutoffLock','TailRotor','BladeWashInt','Exhaust',
                        'GripOpen','GripClose','GripStop',
                       'ReignTest','ReignReturn','ReignTicks',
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

    def test_shared_igniter_recording(self):
        with wave.open(str(ROOT/'Sounds/Effects/AH6L_ReignTicks.wav')) as sound:
            self.assertEqual(sound.getparams()[:4], (1, 2, 48000, 32479))
            self.assertEqual(hashlib.sha256(sound.readframes(32479)).hexdigest(),
                             'f06fcc38d486bbc2a01027af96d9eb8ef0c5fc709a71236a49bd0ecd2ea9c019')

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

    def test_exhaust_loop(self):
        with wave.open(str(ROOT/'Sounds/Effects/AH6L_Exhaust.wav')) as w:
            self.assertEqual(w.getparams()[:4], (1, 2, 48000, 480000))
            pcm = struct.unpack('<480000h', w.readframes(480000))
        self.assertLess(max(map(abs, pcm)), 30000)
        energy = sum(x*x for x in pcm)
        self.assertAlmostEqual(math.sqrt(energy/len(pcm))/32768, .238, delta=.003)
        # Reject long fades or holes at either edge of the repeating sound.
        for i in range(0, len(pcm), 4800):
            power = sum(x*x for x in pcm[i:i+4800])*100/energy
            self.assertTrue(.6 < power < 1.5)

    def test_sustained_flame(self):
        with wave.open(str(ROOT/'Sounds/Effects/AH6L_Flame.wav')) as w:
            self.assertEqual(w.getparams()[:4], (1, 2, 48000, 384000))
            data = w.readframes(384000)
        pcm = struct.unpack('<384000h', data)
        self.assertLess(max(map(abs, pcm)), 31000)
        rms = math.sqrt(sum(x*x for x in pcm)/len(pcm))
        self.assertAlmostEqual(20*math.log10(rms/32768), -15, delta=.01)
        for i in range(0, len(pcm), 4800):
            self.assertTrue(.6 < sum(x*x for x in pcm[i:i+4800])/(4800*rms*rms) < 1.5)
        if importlib.util.find_spec('numpy'):
            import numpy as np
            from Assets.Tools.render_flame import render
            self.assertEqual(data, render())
            # Keep the middle swell, without sustaining the bright ending.
            spectrum = abs(np.fft.rfft(pcm))**2
            hz = np.fft.rfftfreq(len(pcm), 1/48000)
            self.assertGreater(spectrum[(hz >= 140) & (hz < 220)].sum(), .5*spectrum.sum())
            self.assertGreater(spectrum[(hz >= 300) & (hz < 400)].sum(), .15*spectrum.sum())
            # Reject recurring bright bursts even if the loop RMS is stable.
            upper = np.fft.irfft(np.fft.rfft(pcm)*(hz >= 640))
            self.assertLess(np.max(np.std(upper.reshape(-1, 2400), axis=1)), rms*.0001)

    def test_paired_loops(self):
        def samples(name):
            with wave.open(str(ROOT/'Sounds/Effects'/f'AH6L_{name}.wav'), 'rb') as wav:
                fmt = wav.getparams()[:4]
                self.assertEqual(wav.getsampwidth(), 2)
                pcm = struct.unpack(f'<{fmt[0]*fmt[3]}h', wav.readframes(fmt[3]))
                return fmt, [pcm[i::fmt[0]] for i in range(fmt[0])]

        for name in ('Rotor', 'CoreWhine', 'Turbine', 'Burn'):
            companion = 'ForwardDisc' if name == 'Rotor' else name+'Scatter'
            fmt, direct = samples(name)
            other, reflected = samples(companion)
            self.assertEqual(fmt, other, companion)
            text = (ROOT/'Sounds/sdef'/f'AH6L_{companion}.sdef').read_text()
            scale = float(re.search(r'(?m)^gain\s*=\s*([\d.]+)', text)[1])
            for a,b in zip(direct, reflected):
                # Preserve loop period and level without duplicating the waveform.
                energy = sum(x*x for x in a)
                self.assertGreater(energy, 0)
                self.assertAlmostEqual(scale**2*sum(y*y for y in b)/energy, 1, delta=.001)
                self.assertLess(abs(scale*sum(x*y for x,y in zip(a,b))/energy), .001)

    def test_rotor_rhythms(self):
        def samples(name):
            with wave.open(str(ROOT/'Sounds/Effects'/f'AH6L_{name}.wav')) as wav:
                channels, _, rate, n = wav.getparams()[:4]
                self.assertEqual(wav.getsampwidth(), 2)
                return rate, struct.unpack(f'<{n*channels}h', wav.readframes(n))[::channels]

        def order(data, cycles):
            step = 2*math.pi*cycles/len(data)
            return sum(v*complex(math.cos(i*step), math.sin(i*step))
                       for i,v in enumerate(data))/sum(map(abs,data))

        def envelope(data):
            return [abs(x-data[i-1]) for i,x in enumerate(data)]

        rate, tail = samples('TailRotor')
        self.assertEqual(len(tail), 5*rate)
        for harmonic in (1,2,3):
            self.assertGreater(abs(order(tail, 473*harmonic)), .15)
        self.assertGreater(abs(order(envelope(tail), 473)), .30)
        rate, hub = samples('Rotor')
        slap_rate, slap = samples('RotorSlapInt')
        self.assertEqual((slap_rate,len(slap)), (rate,len(hub)))
        self.assertLess(abs(slap[0]-slap[-1]),32)
        # The slap pulse should reinforce the hub's transient, not oppose it.
        beat = order(envelope(hub),159)
        attack = order(envelope(slap),159)
        self.assertGreater(abs(attack),.65)
        self.assertGreater((attack*beat.conjugate()).real,.07)
        # Each continuous layer reinforces the same world blade pass.
        for name in ('RotorFrame', 'ClosedImpact', 'OpenRotor', 'OpenImpact', 'OpenUpper'):
            local_rate, local = samples(name)
            self.assertEqual((local_rate,len(local)), (rate,len(hub)), name)
            self.assertLess(abs(local[0]-local[-1]),32)
            self.assertLess(max(map(abs,local)),31000)
            pulse = order(envelope(local),159)
            self.assertGreater((attack*pulse.conjugate()).real,
                               .15 if name == 'OpenUpper' else .26, name)
        tail_rate, local_tail = samples('OpenTail')
        self.assertEqual((tail_rate,len(local_tail)), (48000,len(tail)))
        self.assertGreater(abs(order(envelope(local_tail),473)),.30)
        rate, wash = samples('BladeWashInt')
        self.assertLess(abs(order(envelope(wash),len(wash)*475*5/(60*rate))),.12)
        local_rate, local_wash = samples('OpenWash')
        self.assertEqual((local_rate,len(local_wash)), (rate,len(wash)))
        self.assertLess(abs(order(envelope(local_wash),len(wash)*475*5/(60*rate))),.12)

    def test_cabin_rotor_mix(self):
        # Check the selected mix even on a machine without the authoring tools.
        for name, digest in [
            ('OpenRotor', 'b884924e984b00d0809b46db536b113c64f86aad2e6b3be4651169973713bb33'),
            ('OpenImpact', '338bbef531fa9f22c7468a9a84cd60cc3ed03bae9086f58b474097f208dc0ef1'),
            ('OpenUpper', 'b29848803a3b3308c010e56a3142897cf5608d05d049a926749b28404d3b58a3'),
            ('RotorFrame', 'a7ab14a8f9e97f71c6936e3b3a3eacbd0240757f24e84439c2633d6f708ba22f'),
            ('ClosedImpact', '561a8bf62b8581ba846804ca5fe4e397260e23743fbaf92a792624e15312874d'),
            ('OpenBass', 'b3e69869d9548500c380dc3b0dd47a01cc1373a71c2cdabe22cb49ede11201e7'),
        ]:
            with wave.open(str(ROOT/'Sounds/Effects'/f'AH6L_{name}.wav')) as w:
                self.assertEqual(w.getparams()[:4], (1, 2, 44100, 175424))
                self.assertEqual(hashlib.sha256(w.readframes(w.getnframes())).hexdigest(), digest)
            source = (ROOT/'Sounds/sdef'/f'AH6L_{name}.sdef').read_text()
            self.assertIn(f'wave = "Effects/AH6L_{name}"', source)
            self.assertIn('gain = 2.0', source.splitlines())
            self.assertIn('position = {0, 0, 0}', source)

    @unittest.skipUnless(importlib.util.find_spec('numpy'), 'Rotor authoring requires NumPy')
    def test_cabin_beat_matches_render(self):
        from Assets.Tools import render_cabin_rotor as rotor
        loops = rotor.render()
        self.assertEqual(set(loops), {f'AH6L_{n}.wav' for n in (
            'OpenRotor', 'OpenUpper', 'OpenImpact', 'OpenBass', 'RotorFrame', 'ClosedImpact')})
        for name, data in loops.items():
            with wave.open(str(ROOT/'Sounds/Effects'/name)) as w:
                self.assertTrue(w.readframes(w.getnframes()) == data, name)

    @unittest.skipUnless(importlib.util.find_spec('numpy'), 'Rotor analysis requires NumPy')
    def test_exterior_rotor_bass(self):
        from Assets.Tools import render_cabin_rotor as rotor
        import numpy as np

        loops = rotor.exterior()
        seat = 10**(-5/20)
        far = 1.8*1.2*1.85 + (1-seat)
        for source, name in [('Rotor','FarRotor'), ('RotorSlapInt','FarRotorSlap')]:
            path = ROOT/'Sounds/Effects'/f'AH6L_{name}.wav'
            with wave.open(str(path)) as w:
                self.assertTrue(w.readframes(w.getnframes()) == loops[path.name])
            direct = rotor.samples(path.with_name(f'AH6L_{source}.wav'))
            distant = rotor.samples(path)
            self.assertLess(abs(distant[0]-distant[-1])*32768, 32)
            self.assertLess(max(abs(distant))*32768, 31000)
            # Compare the summed player beat at full reinforcement with the
            # old same-sample pair. A timing shift would fail the upper null.
            ref = np.fft.rfft(direct)
            mix = np.fft.rfft((seat*direct + far*distant)/(seat+far))
            low = (rotor.HZ >= 35) & (rotor.HZ <= 122)
            high = rotor.HZ >= 180
            norm = np.linalg.norm
            self.assertAlmostEqual(20*np.log10(norm(mix[low])/norm(ref[low])), -9, delta=.15)
            self.assertLess(norm((mix-ref)[high])/norm(ref[high]), .003)

    @unittest.skipUnless(importlib.util.find_spec('numpy'), 'Rotor analysis requires NumPy')
    def test_blade_alignment_through_load_and_buffet(self):
        from Assets.Tools import render_cabin_rotor as rotor
        import numpy as np

        def layer(name):
            return rotor.samples(ROOT/'Sounds/Effects'/f'AH6L_{name}.wav')

        reference = np.fft.rfft(layer('RotorSlapInt')).conj()

        def lag(x):
            index = int(np.argmax(np.fft.irfft(np.fft.rfft(x)*reference)))
            return min(index, len(x)-index)

        frame, disc, hit, closed, accent = map(layer, (
            'OpenRotor', 'OpenUpper', 'OpenImpact', 'RotorFrame', 'ClosedImpact'))
        for track in (frame, disc, hit, closed, accent):
            self.assertLessEqual(lag(track), 1)
        for load in (1, 1.4, 2, 3.86):
            self.assertEqual(lag(frame+disc+load*hit), 0)
        self.assertEqual(lag(frame+1.55*disc+4.2*hit), 0)
        self.assertEqual(lag(closed+accent), 0)
        self.assertEqual(lag(closed+2.7*accent), 0)
        # At rest the split fitted tracks recover the original frame pulse.
        original = rotor.samples(ROOT/'Assets/Source/CabinRotor/AH6L_RotorFrame.wav')
        self.assertLessEqual(np.max(abs(4*(closed+accent)-2.72*original)), 4/32768)

    def test_world_buffet_reuses_full_load_rotor(self):
        def definition(name):
            return (ROOT/'Sounds/sdef'/f'AH6L_{name}.sdef').read_text()

        layers = {'BuffetHub':'RotorThumpInt', 'BuffetSlap':'RotorSlapInt'}
        for name, normal in layers.items():
            source = definition(name)
            wave = re.search(r'(?m)^wave = "([^"]+)"', definition(normal))[1]
            self.assertIn(f'wave = "{wave}"', source)
            self.assertIn('gain = 1.0\n', source)

    def test_airborne_source_placement_and_range(self):
        aircraft = (ROOT/'AH-6L.lua').read_text(encoding='utf-8')

        def vector(text, key):
            match = re.search(r'(?m)^\s*'+key+r'\s*=\s*\{([^}]+)\}', text)
            self.assertIsNotNone(match, key)
            xyz = tuple(float(x) for x in match.group(1).split(','))
            self.assertEqual(len(xyz), 3)
            return xyz

        def source(name):
            return (ROOT/'Sounds/sdef'/f'AH6L_{name}.sdef').read_text()

        # The model connector is slightly offset from the nominal aircraft hub.
        hub = vector(aircraft, 'rotor_pos')
        # Relative tail hub station from the FM (inches converted to metres).
        tail = (-192*.0254,hub[1]-28.9*.0254,-11*.0254)
        self.assertLess(math.dist(vector(source('TailRotor'), 'position'),tail),.02)
        for name in ('RotorThumpInt', 'RotorSlapInt', 'BladeWashInt', 'RotorWhistleInt',
                     'BuffetHub','BuffetSlap'):
            self.assertLess(math.dist(vector(source(name), 'position'), hub), .02, name)
            radius = 16 if name == 'RotorThumpInt' else 27
            self.assertIn(f'inner_radius = {radius}\n', source(name))
        self.assertIn('inner_radius = 27\n', source('TailRotor'))
        thump = source('RotorThumpInt')
        self.assertIn('silent_radius = 0\n', thump)
        self.assertIn('peak_radius = 1.95\n', thump)
        self.assertIn('gain = 1.65\n', thump)
        self.assertIn('gain = 1.2\n', source('RotorSlapInt'))
        self.assertIn('gain = 1.0\n', source('BladeWashInt'))
        for name in ('ForwardDisc','CoreWhineScatter','TurbineScatter','BurnScatter'):
            text = source(name)
            self.assertEqual(vector(text, 'position'), (1.85,.853,0) if name=='ForwardDisc' else (1.6,.15,0))
            self.assertIn('outer_radius = 5\n', text)
            self.assertIn('inner_radius = '+('2.5' if name=='ForwardDisc' else '2')+'\n', text)
            if name == 'BurnScatter':
                # Both seats, including a metre of head travel, stay silent.
                # Keep the original 2–5 m exterior falloff.
                radii = dict(re.findall(r'(?m)^(\w+)_radius = ([\d.]+)$', text))
                silent = float(radii['silent'])
                self.assertLess(silent, float(radii['peak']))
                self.assertEqual(radii['peak'], radii['inner'])
                for seat in ((.83,.13,.38), (.83,.13,-.38)):
                    self.assertLess(math.dist(vector(text, 'position'), seat) + 1, silent, name)
            elif name.endswith('Scatter'):
                self.assertNotIn('silent_radius', text)
                self.assertNotIn('peak_radius', text)
        nozzle = aircraft.split('engines_nozzles', 1)[1]
        self.assertEqual(vector(source('Flame'), 'position'), vector(nozzle, 'pos'))
        exhaust = source('Exhaust')
        self.assertEqual(vector(exhaust, 'position'), vector(nozzle, 'pos'))
        self.assertEqual(vector(exhaust, 'direction'), (-1,0,0))
        self.assertIn('cone_inner_angle = 35\n', exhaust)
        self.assertIn('cone_outer_angle = 115\n', exhaust)
        self.assertIn('cone_outer_gain = 0.10\n', exhaust)
        self.assertIn('inner_radius = 19.6\n', exhaust)
        self.assertIn('silent_radius = 4\n', exhaust)
        self.assertIn('peak_radius = 7\n', exhaust)
        for seat in ((.83,.13,.38), (.83,.13,-.38)):
            # Include room for head motion in either seat.
            self.assertLess(math.dist(vector(exhaust, 'position'), seat) + 1, 4)
        for name in ('StarterMotor', 'CoreSweep', 'CoreWhine', 'LightOff', 'Burn', 'Flame', 'Turbine'):
            radii = dict(re.findall(r'(?m)^\s*(inner|outer)_radius\s*=\s*([\d.]+)', source(name)))
            # Both seated listeners are inside the engine's reference distance.
            # The direct engine carries farther than the crew positions.
            for seat in ((.83,.13,.38), (.83,.13,-.38)):
                self.assertGreater(float(radii['inner']), math.dist(vector(source(name), 'position'), seat), name)
            expected = {'StarterMotor': 25, 'CoreSweep': 25, 'Turbine': 9.5}
            self.assertEqual(float(radii['inner']), expected.get(name, 11), name)
            self.assertGreater(float(radii['outer']), float(radii['inner']), name)
            self.assertGreaterEqual(float(radii['outer']), 100, name)

    def test_distant_source_pairing_and_seat_exclusion(self):
        def fields(name):
            text = (ROOT/'Sounds/sdef'/f'AH6L_{name}.sdef').read_text()
            return dict(re.findall(r'(?m)^(\w+) = (.+)$', text))

        rotors = ('RotorThumpInt','RotorSlapInt','BladeWashInt','RotorWhistleInt',
                  'BuffetHub','BuffetSlap','TailRotor')
        exterior = {'RotorThumpInt':'FarRotor', 'BuffetHub':'FarRotor',
                    'RotorSlapInt':'FarRotorSlap', 'BuffetSlap':'FarRotorSlap'}
        for name in (*rotors,'CoreWhine','Burn','Flame','Turbine','StarterMotor','CoreSweep','LightOff'):
            near, far = fields(name), fields('Far'+name)
            position = tuple(map(float, far['position'].strip('{}').split(',')))
            silent, peak = float(far['silent_radius']), float(far['peak_radius'])
            for seat in ((.83,.13,.38), (.83,.13,-.38)):
                self.assertLess(math.dist(position, seat) + 1, silent, name)
            self.assertTrue(silent < peak <= float(far['inner_radius']))
            self.assertAlmostEqual(float(far['gain'])/float(near['gain']), 1.8 if name in rotors else 1)
            for prop in ('gain','silent_radius','peak_radius'):
                near.pop(prop, None)
                far.pop(prop)
            if name in exterior:
                self.assertEqual(near.pop('wave'), '"Effects/AH6L_'+(
                    'RotorSlapInt' if 'Slap' in name else 'Rotor')+'"')
                self.assertEqual(far.pop('wave'), f'"Effects/AH6L_{exterior[name]}"')
            self.assertEqual(near, far, name)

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
        self.assertGreater(amplitude('Turbine', 4088), .015)
        self.assertGreater(amplitude('Turbine', 5256), .003)
        self.assertGreater(amplitude('GearMesh', 408), .08)
        self.assertGreater(amplitude('Accessory', 538), .05)
        for hz in (5832, 9594, 11664):
            self.assertLess(amplitude('CoreWhine', hz), .0001)
            self.assertLess(amplitude('Turbine', hz), .0001)
            self.assertLess(amplitude('GearMesh', hz), .0001)
            self.assertLess(amplitude('Accessory', hz), .0001)

    def test_switch_click_and_combustion_envelopes(self):
        def samples(name):
            with wave.open(str(ROOT/'Sounds/Effects'/f'AH6L_{name}.wav'), 'rb') as sound:
                self.assertEqual(sound.getparams()[:3], (1, 2, 48000))
                n = sound.getnframes()
                return struct.unpack(f'<{n}h', sound.readframes(n))

        def power(samples):
            return sum(x*x for x in samples)/len(samples)

        # Give the power lever a brief lower body while keeping the smaller
        # toggle light. The old sustained contactor thump fails both limits.
        click = samples('Contactor')
        self.assertLess(len(click), 4800)
        self.assertGreater(power(click[:960]), 1000**2)
        self.assertLess(power(click[1440:]), .05 * power(click[:960]))
        smoothed = [sum(click[i:i+48])/48 for i in range(len(click)-47)]
        self.assertTrue(.08 < power(smoothed)/power(click) < .18)
        up, down = samples('Toggle'), samples('ToggleDown')
        for toggle in (up, down):
            self.assertLess(power([sum(toggle[i:i+48])/48 for i in range(len(toggle)-47)]), .05*power(toggle))
        opened, locked = samples('CutoffOpen'), samples('CutoffLock')
        left, right, stop = samples('GripOpen'), samples('GripClose'), samples('GripStop')
        self.assertNotEqual(left, right)
        def mixed_peak(name, data):
            text = (ROOT/'Sounds/sdef'/f'AH6L_{name}.sdef').read_text()
            return float(re.search(r'(?m)^gain = ([\d.]+)', text)[1]) * max(map(abs, data))

        for name, rub in (('GripOpen', left), ('GripClose', right)):
            self.assertGreater(len(rub), 48000)
            # Initial turn followed by quieter continuous friction.
            self.assertGreater(power(rub[:16000]), 2 * power(rub[16000:]))
            self.assertLess(mixed_peak(name, rub), .85 * mixed_peak('GripStop', stop))
            # Limit rapid level fluctuations in the sustained rub: the central
            # 90% of 10 ms windows should span less than 3 dB.
            levels = sorted(power(rub[i:i+480]) for i in range(16800, len(rub)-1440, 480))
            self.assertLess(levels[int(.95*len(levels))], 2 * levels[int(.05*len(levels))])
        self.assertLess(len(stop), 6000)
        self.assertLess(power(stop[-480:]), .005 * power(stop[:960]))
        # Relative high-frequency content at 48 kHz, independent of gain.
        # Preserve the metallic toggle edge and the brighter spring return.
        def brightness(data):
            return power([b-a for a,b in zip(data,data[1:])])/power(data)
        # Keep the rounded low-mid character through the grip crossfade.
        for rub in (left, right):
            for section in (rub[:16000], rub[16800:]):
                self.assertTrue(.0025 < brightness(section) < .0075)
        self.assertTrue(.3 < brightness(click) < .65 < brightness(opened) < brightness(locked))
        self.assertTrue(.8 < brightness(up) < 1 < brightness(down))
        press = samples('CautionTest')
        self.assertNotIn(press, (up, down, click))
        self.assertLess(len(press), 4800)
        self.assertLess(power(press[-384:]), .005 * power(press[:960]))
        test, spring = samples('ReignTest'), samples('ReignReturn')
        self.assertEqual(len({test, spring, press, up, down}), 5)
        for throw in (test, spring):
            self.assertLess(len(throw), 4800)
            self.assertLess(power(throw[-384:]), .01*power(throw[:960]))
        ticks = samples('ReignTicks')
        self.assertTrue(32000 < len(ticks) < 33000)
        self.assertFalse(any(ticks[:480]+ticks[-480:]))
        # The seven recorded discharges retain their uneven spacing.
        peaks = [max(range(i*len(ticks)//7, (i+1)*len(ticks)//7), key=lambda j: abs(ticks[j]))
                 for i in range(7)]
        self.assertTrue(all(abs(ticks[i])>2500 for i in peaks))
        self.assertTrue(all(70*48 < b-a < 125*48 for a,b in zip(peaks,peaks[1:])))
        for sound in (click, up, down, opened, locked):
            self.assertLess(len(sound), 4800)
            self.assertGreater(power(sound[:960]), 1000**2)
            self.assertLess(power(sound[-384:]), .005*power(sound[:960]))
        # Compare the contacts near 12 and 21 ms. Opening leads with the
        # stronger hit, whereas the returning collar lands harder at the end.
        def contact_ratio(sound):
            return power(sound[11*48:16*48])/power(sound[19*48:24*48])
        self.assertTrue(1 < contact_ratio(opened) < 2)
        self.assertTrue(.15 < contact_ratio(locked) < .4)

        # The pressure pulse and rumble give way to a quieter, brighter
        # rush while the separate N1-driven flame loop builds.
        catch = samples('LightOff')
        self.assertEqual(len(catch), round(6.4 * 48000))
        pulse = power(catch[:9600])
        swell = power(catch[24000:48000])
        self.assertGreater(pulse, 3000**2)
        self.assertGreater(swell, pulse)
        self.assertGreater(power(catch[96000:120000]), .3 * swell)
        body = catch[3*48000:4*48000]
        rush = catch[4*48000:5*48000]
        self.assertGreater(power(body), .25 * swell)
        self.assertTrue(.05 * swell < power(rush) < power(body))
        self.assertGreater(brightness(rush), 2 * brightness(body))
        self.assertLess(power(catch[5*48000:]), .1 * power(rush))
        self.assertLess(power(catch[-24000:]), .01 * swell)

    def test_avionics_door_fit_and_alerts(self):
        self.run_lua('cabin_tests.lua')

    def test_cockpit_crew_toggle(self):
        self.run_lua('cockpit_crew_tests.lua')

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
