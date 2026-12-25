"""Reversible radio animation pass on the pinned EDM v10 breaker cockpit."""
# SPDX-License-Identifier: GPL-3.0-only
import hashlib
import math
import struct

BREAKER_SHA = '1c17e1f156121d6c8d6b27ea7161fb4af99387016e8c200374a6d57af9c43c8b'
ANIMATION = b'model::ArgAnimationNode\0'
MODE = b'ar_ARC-186 mode select switch'
DRUM = b'ar_ARC-186.003'
TUNE = b'ar_ARC-210 chan/freq knob'
PUSH_ARG = 911
# Original two basis vectors retained for byte-exact reversal (including roundoff).
BASIS = bytes.fromhex('00000020baa6f3bd000000b0cd36113e1aa9a0dfffffefbf0000000000000000'
                      '000000506e7a4b3e34292cdfffffef3f000000e08570583e')


def end(data, name):
    return data.index(name) + len(name)


def animate(base):
    if hashlib.sha256(base).hexdigest() != BREAKER_SHA:
        raise ValueError('Unreviewed radio animation input')
    data = bytearray(base)
    # Align the 10 MHz drum in its window without rotating its shaft or
    # changing the 13 detents. Rotate the local Y/Z basis around X.
    offset = end(data, DRUM) + 40
    y = struct.unpack_from('<3d', base, offset)
    z = struct.unpack_from('<3d', base, offset+32)
    a = math.radians(-12)
    for i in range(3):
        struct.pack_into('<d', data, offset+8*i, math.cos(a)*y[i]+math.sin(a)*z[i])
        struct.pack_into('<d', data, offset+32+8*i, math.cos(a)*z[i]-math.sin(a)*y[i])

    # Insert TR at the middle detent; extend the original OFF->TR rotation
    # by one equal angular step on the same shaft.
    offset = end(data, MODE) + 260
    off = struct.unpack_from('<4d', data, offset+12)
    tr = struct.unpack_from('<4d', data, offset+52)
    dot = sum(x*y for x, y in zip(off, tr))/sum(y*y for y in tr)
    df = [2*dot*y-x for x, y in zip(off, tr)]
    struct.pack_into('<I', data, offset, 3)
    struct.pack_into('<d', data, offset+44, .5)
    data[offset+84:offset+84] = struct.pack('<5d', 1, *df)

    # Add a position track to the existing rotation. Match the neighboring
    # LOAD key's stroke and direction; keep the connector and pivot fixed.
    button = end(data, b'al_ARC-210 load button') + 268
    travel = [b-a for a, b in zip(struct.unpack_from('<3d', data, button),
                                  struct.unpack_from('<3d', data, button+32))]
    offset = end(data, TUNE)
    size = struct.unpack_from('<I', data, 5)[0]
    struct.pack_into('<I', data, data.index(TUNE)-8, data[9:9+size].count(0))
    data[offset+248:offset+252] = struct.pack('<III8d', 1, PUSH_ARG, 2, 0, 0, 0, 0, 1, *travel)
    data[9+size:9+size] = ANIMATION
    struct.pack_into('<I', data, 5, size+len(ANIMATION))
    return bytes(data)


def strip(data):
    """Recover the exact breaker input and reject any edits outside this pass."""
    if ANIMATION not in data[:1500]:
        return data
    base = bytearray(data)
    size = base.index(ANIMATION)-9
    del base[9+size:9+size+len(ANIMATION)]
    struct.pack_into('<I', base, 5, size)
    struct.pack_into('<I', base, base.index(TUNE)-8, 55)
    offset = end(base, TUNE)+248
    base[offset:offset+76] = bytes(4)
    offset = end(base, MODE)+260
    struct.pack_into('<I', base, offset, 2)
    struct.pack_into('<d', base, offset+44, 1)
    del base[offset+84:offset+124]
    offset = end(base, DRUM)+40
    base[offset:offset+len(BASIS)] = BASIS
    if animate(base) != data:
        raise ValueError('Modified radio animation tracks')
    return bytes(base)
