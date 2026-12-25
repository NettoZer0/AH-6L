"""Build a standalone, local listening tool from the selected AH-6L sounds."""
import base64
import hashlib
import json
import math
from pathlib import Path
import re
import uuid
import wave

from assemble import ROOT, safe_output, sha
from build import output_root

UI = Path(__file__).with_name('SoundComposer')


def listening_presets(channels):
    """Sample the runtime controllers with representative inputs, before SDEF gain."""
    from lupa.lua51 import LuaRuntime

    listener = (UI/'listener.lua').read_text(encoding='utf-8')
    # N1, Nr, airspeed (m/s), blade emphasis /14, cyclic cue /31 (square-root encoded).
    phases = {
        'startup': (0, 0, 0, 0, 0),
        'idle': (.64, .63, 0, 0, 0),
        'hover': (.905, 1, 0, 2, 0),
        'cruise': (.89, 1, 50, 4, 0),
        'loaded': (.96, .99, 35, 11, 20),
    }
    presets = {}
    for view in ('open', 'closed', 'outside'):
        for phase, inputs in phases.items():
            runtime = LuaRuntime()
            env = runtime.globals()
            env.ROOT, env.VIEW = ROOT.as_posix()+'/', view
            sample = runtime.execute(listener)
            length = 42 if phase == 'startup' else 8
            tracks, curves = {}, {}
            frame = {}

            def capture(name, host, gain, pitch, hit):
                if name not in channels:
                    raise ValueError('Missing preset source: '+name)
                # With doors on the same sample can also play on a cabin host.
                # Keep a single trim, filtering only the world contribution.
                direct, filtered, rate, once = frame.get(name, (0, 0, pitch, hit))
                if rate != pitch or hit != once:
                    raise ValueError('Incompatible playback for '+name)
                if host == 'world' and view == 'closed':
                    filtered += .32*gain
                else:
                    direct += gain
                frame[name] = direct, filtered, rate, once

            env.capture = capture
            for tick in range(length*20 if phase == 'startup' else 1):
                frame.clear()
                sample(tick if phase == 'startup' else None, *inputs)
                for name, (direct, filtered, rate, hit) in frame.items():
                    if not direct and not filtered:
                        continue
                    point = [round(v, 7) for v in (direct, filtered, rate)]
                    events = tracks.setdefault(name, [])
                    if hit or not events:
                        events.append(dict(start=tick/20, duration=0, level=point[0],
                                           filtered=point[1], pitch=point[2], endPitch=point[2]))
                    if phase == 'startup' and not hit:
                        curve = curves.setdefault(name, [])
                        if tick != round(events[0]['start']*20)+len(curve):
                            raise ValueError('Unexpected loop restart: '+name)
                        curve.append(point)
            for name, curve in list(curves.items()):
                event = tracks[name][0]
                event['duration'] = len(curve)/20
                if all(v == curve[0] for v in curve):
                    del curves[name]
                else:
                    event['automated'] = True
            presets[view+'_'+phase] = dict(view=view, phase=phase, length=length,
                                           tracks=tracks, curves=curves)
    return presets


def catalogue():
    selected = set(json.loads((ROOT/'Build/runtime.json').read_text())['files'])
    definitions = {}
    for name in sorted(selected):
        if not name.startswith('Sounds/sdef/AH6L_') or not name.endswith('.sdef'):
            continue
        key = Path(name).stem.removeprefix('AH6L_')
        fields = dict(re.findall(r'(?m)^\s*(wave|inherit|pitch|gain)\s*=\s*"?([\w./+-]+)',
                                 (ROOT/name).read_text(encoding='utf-8')))
        definitions[key] = fields

    def resolve(key, seen=()):
        if key in seen:
            raise ValueError('Circular sound definition: ' + key)
        fields = definitions[key]
        if 'inherit' in fields:
            parent = fields['inherit'].removeprefix('AH6L_')
            return resolve(parent, (*seen, key)) | fields
        return fields

    channels, samples = {}, {}
    for key in definitions:
        if key == 'NONE':
            continue  # Aircraft silence placeholder.
        fields = resolve(key)
        name = 'Sounds/' + fields['wave'].removesuffix('.wav') + '.wav'
        if name not in selected or not re.fullmatch(r'Sounds/Effects/AH6L_\w+\.wav', name):
            raise ValueError('Unselected wave: ' + name)
        sample = Path(name).stem.removeprefix('AH6L_')
        gain, pitch = (float(fields.get(k, 1)) for k in ('gain', 'pitch'))
        if not all(math.isfinite(v) and v > 0 for v in (gain, pitch)):
            raise ValueError('Invalid sound settings: ' + key)
        channels[key] = dict(sample=sample, gain=gain, pitch=pitch)
        if sample in samples:
            continue
        with wave.open(str(ROOT/name), 'rb') as wav:
            frames, count = wav.getnframes(), wav.getnchannels()
            data = wav.readframes(frames)
            if not frames or count not in (1, 2) or wav.getsampwidth() != 2 or len(data) != frames*count*2:
                raise ValueError('Expected complete 16-bit mono/stereo PCM: ' + name)
            samples[sample] = dict(rate=wav.getframerate(), channels=count, frames=frames,
                                   sha256=sha(ROOT/name), pcm=base64.b64encode(data).decode('ascii'))
    identity = [channels, {key: v['sha256'] for key, v in samples.items()}]
    fingerprint = hashlib.sha256(json.dumps(identity, sort_keys=True).encode()).hexdigest()
    return dict(channels=channels, samples=samples, fingerprint=fingerprint)


def main():
    data = catalogue()
    data['presets'] = listening_presets(data['channels'])
    html = (UI/'index.html').read_text(encoding='utf-8')
    for name in ('style.css', 'scenes.js', 'audio.js', 'composer.js'):
        html = html.replace('/* ' + name + ' */', (UI/name).read_text(encoding='utf-8'))
    html = html.replace('/* sounds */', json.dumps(data, separators=(',', ':')).replace('<', r'\u003c'))
    folder = safe_output(output_root()/'sound_composer')
    folder.mkdir(parents=True, exist_ok=True)
    path = safe_output(folder/'AH-6L Sound Composer.html')
    temp = folder/(uuid.uuid4().hex + '.tmp')
    with temp.open('x', encoding='utf-8', newline='\n') as f:
        f.write(html)
    temp.replace(path)
    print(f"{len(data['channels'])} channels, {len(data['samples'])} samples: {path}")


if __name__ == '__main__':
    main()
