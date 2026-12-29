"""Sustain the low flame sound in the middle of AH6L_LightOff."""
import argparse
from pathlib import Path
import sys
import wave

import numpy as np

ROOT = Path(__file__).resolve().parents[2]
RATE = 48000


def render():
    with wave.open(str(ROOT/'Sounds/Effects/AH6L_LightOff.wav')) as source:
        if source.getparams()[:4] != (1, 2, RATE, 307200):
            raise ValueError('Expected the 6.4 second light-off')
        # The broad 190 Hz swell overlaps the start of the brighter rush.
        source.setpos(round(1.85*RATE))
        body = np.frombuffer(source.readframes(round(1.5*RATE)), '<i2') / 32768.

    # Four overlapping 400 ms excerpts per instant. Offset each pass so
    # the same short swell never repeats on a fixed beat. Overlap across
    # the wrap too; the sum of squared windows is constant.
    hop = RATE//10
    index = np.arange(4*hop)
    window = np.sin(np.pi*index/len(index))**2 / np.sqrt(1.5)
    loop = np.zeros(8*RATE)
    rng = np.random.default_rng(6)
    for start in range(0, len(loop), hop):
        offset = rng.integers(len(body)-len(index)+1)
        loop[(start+index) % len(loop)] += window*body[offset+index]
    # Gently even out interference between overlapping low tones. Measure
    # over a circular window so the gain is also continuous at the seam.
    pad = round(.055*RATE)
    energy = np.cumsum(np.pad(loop**2, pad, mode='wrap'))
    loop /= ((energy[2*pad:]-energy[:-2*pad])/(2*pad))**.35
    loop -= loop.mean()
    # The rush rises sharply across the source excerpt. Reordering it turns
    # that rise into recurring bursts. Keep the swell and its 300–400 Hz
    # body, tapering off the rush with a circular, zero-phase low-pass.
    hz = np.fft.rfftfreq(len(loop), 1/RATE)
    response = np.cos(np.clip((hz-400)/240, 0, 1)*np.pi/2)**2
    loop = np.fft.irfft(np.fft.rfft(loop)*response)
    loop *= 10**(-15/20)/loop.std()
    # Rotate to a quiet boundary without cutting or fading the waveform.
    loop = np.roll(loop, -int(np.argmin(loop**2 + np.roll(loop, 1)**2)))
    pcm = np.rint(loop*32768)
    if not np.isfinite(pcm).all() or np.max(np.abs(pcm)) >= 31000 or abs(pcm[0]-pcm[-1]) >= 32:
        raise ValueError('Check flame headroom and loop boundary')
    return pcm.astype('<i2').tobytes()


def main():
    sys.path.insert(0, str(ROOT/'Build'))
    from assemble import safe_output
    from build import output_root
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--output', type=Path, required=True)
    output = safe_output(parser.parse_args().output)
    if not output.is_relative_to(output_root()) or output.exists():
        parser.error('Choose a fresh directory under the external build root')
    data = render()
    output.mkdir(parents=True)
    path = output/'AH6L_Flame.wav'
    with wave.open(str(path), 'wb') as dst:
        dst.setparams((1, 2, RATE, 0, 'NONE', 'not compressed'))
        dst.writeframes(data)
    print(path)


if __name__ == '__main__':
    main()
