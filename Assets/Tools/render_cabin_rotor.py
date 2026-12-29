"""Render the synchronized cabin loops and the exterior main rotor reinforcement."""
import argparse
from pathlib import Path
import sys
import wave

import numpy as np

ROOT = Path(__file__).resolve().parents[2]
RATE, FRAMES = 44100, 175424
OPEN_MAIN = np.sqrt(10**1.4 - 1)*1.05/1.8
HZ = np.fft.rfftfreq(FRAMES, 1/RATE)


def samples(path):
    with wave.open(str(path), 'rb') as src:
        if src.getparams()[:4] != (1, 2, RATE, FRAMES):
            raise ValueError(f'Unexpected rotor format or period: {path}')
        return np.frombuffer(src.readframes(FRAMES), dtype='<i2', count=FRAMES) / 32768.


def pcm(samples, gain):
    # SDEF gain restores the headroom reserved for the 16-bit file.
    data = np.rint(samples * (32768 / gain))
    if not np.isfinite(data).all() or np.max(np.abs(data)) >= 31000 or abs(data[0]-data[-1]) >= 32:
        raise ValueError('Check rotor headroom and loop boundary')
    return data.astype('<i2').tobytes()


def ramp(lo, hi):
    return np.sin(np.clip((HZ-lo)/(hi-lo), 0, 1)*np.pi/2)**2


def filtered(x, response):
    # Circular filtering preserves phase and wraps across the loop seam.
    return np.fft.irfft(np.fft.rfft(x)*response)


def rumble_band(x, upper):
    low = filtered(x, (1-upper)*ramp(32, 62))
    # Level the rumble over 55 ms without changing its RMS before the trim.
    power = filtered(low**2, np.exp(-.5*(2*np.pi*HZ*.055)**2))
    bass = low * (low.var()/(power+.2*low.var()))**.35
    bass *= low.std()/bass.std()
    return bass


def exterior():
    # At full distance gain, controlRotor adds the seat difference to the
    # distant beat. Target -9 dB for the sum while leaving the near loop alone.
    seat = 10**(-5/20)
    far = 1.8*1.2*1.85 + (1-seat)
    trim = (10**(-9/20)*(seat+far)-seat)/far
    upper = ramp(122, 164)
    loops = {}
    for original, name in [('Rotor','FarRotor'), ('RotorSlapInt','FarRotorSlap')]:
        x = samples(ROOT/'Sounds/Effects'/f'AH6L_{original}.wav')
        y = filtered(x, upper) + trim*rumble_band(x, upper)
        # Removing lows exposes a handful of peaks above PCM headroom.
        # Round only their tips; keep the existing world and SDEF gains.
        peak = np.abs(y) > .92
        y[peak] = np.sign(y[peak])*(.92 + .025*np.tanh((np.abs(y[peak])-.92)/.025))
        loops[f'AH6L_{name}.wav'] = pcm(y, 1)
    return loops


def render():
    stems = ROOT/'Assets/Source/CabinRotor'
    frame = samples(stems/'AH6L_RotorFrame.wav')
    rumble, disc, thump, slap = (samples(stems/f'AH6L_Open{part}.wav')
                                 for part in ('Rumble', 'Disc', 'Thump', 'Slap'))
    upper = ramp(122, 164)
    # Align the signed waveforms over all 159 passes so they reinforce one
    # another. Matching only the loudest part of each envelope can put the
    # waveforms in opposition. Never bake in a delay from a particular flight.
    reference = np.fft.rfft(samples(ROOT/'Sounds/Effects/AH6L_RotorSlapInt.wav'))

    def aligned(x):
        spectrum = np.fft.rfft(x)*upper
        correlation = np.fft.irfft(spectrum*reference.conj())
        lag = int(np.argmax(correlation))
        if lag > FRAMES//2:
            lag -= FRAMES
        if abs(lag) > RATE*.002:
            raise ValueError('Unexpected blade timing: check the source recordings')
        shifted = np.roll(np.fft.irfft(spectrum), -lag)
        # Taper just the upper band at the new cut between impacts.
        edge = np.sin(np.linspace(0, np.pi/2, 32))**2
        shifted[:len(edge)] *= edge
        shifted[-len(edge):] *= edge[::-1]
        return shifted

    pulse = aligned(frame)
    disc_top = aligned(rumble+disc)
    impact = aligned(thump)+aligned(slap)
    bass = rumble_band(rumble+disc, upper)
    # Split part of the frame pulse into the impact track. At equal
    # playback levels they sum to the original unloaded frame (including
    # the .001 open slap floor). Additional gain affects only the impacts.
    # All five upper tracks use a 2x SDEF and 2x live gain for PCM headroom.
    closed_hit = .60*(disc_top+impact)
    return {
        'AH6L_OpenRotor.wav': pcm(2.65*pulse - (1-.001*OPEN_MAIN)*impact, 4),
        'AH6L_OpenUpper.wav': pcm(OPEN_MAIN*disc_top, 4),
        'AH6L_OpenImpact.wav': pcm(impact, 4),
        'AH6L_OpenBass.wav': pcm(bass, 2),
        'AH6L_RotorFrame.wav': pcm(2.72*frame - closed_hit, 4),
        'AH6L_ClosedImpact.wav': pcm(closed_hit, 4),
    }


def main():
    sys.path.insert(0, str(ROOT/'Build'))
    from assemble import safe_output
    from build import output_root
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--output', type=Path, required=True)
    output = safe_output(parser.parse_args().output)
    if not output.is_relative_to(output_root()) or output.exists():
        parser.error('Choose a fresh directory under the external build root')
    loops = render() | exterior()
    output.mkdir(parents=True)
    for name, data in loops.items():
        with wave.open(str(output/name), 'wb') as dst:
            dst.setparams((1, 2, RATE, FRAMES, 'NONE', 'not compressed'))
            dst.writeframes(data)
        print(output/name)


if __name__ == '__main__':
    main()
