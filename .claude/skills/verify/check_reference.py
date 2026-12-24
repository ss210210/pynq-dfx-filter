"""Compare the HLS testbench output with reference() in pynq/dfx_filter.py.

usage: check_reference.py <repo root> <folder holding <filter>/tb_in.pgm and tb_out.pgm>
"""
import os
import sys
import types

import numpy as np

# The driver imports pynq, which only exists on the board. reference() does not use it.
stub = types.ModuleType('pynq')
stub.Overlay = stub.allocate = stub.MMIO = None
sys.modules['pynq'] = stub
sys.dont_write_bytecode = True
sys.path.insert(0, os.path.join(sys.argv[1], 'pynq'))
from dfx_filter import FILTERS, reference  # noqa: E402

PARAM = {'sharpen': 1}      # same values as hls/src/tb.cpp


def pgm(path):
    with open(path, 'rb') as f:
        assert f.readline().strip() == b'P5'
        w, h = map(int, f.readline().split())
        f.readline()
        return np.frombuffer(f.read(), np.uint8).reshape(h, w)


bad = 0
for name in FILTERS:
    folder = os.path.join(sys.argv[2], name)
    want = reference(name, pgm(os.path.join(folder, 'tb_in.pgm')), PARAM.get(name, 0))
    n = int((want != pgm(os.path.join(folder, 'tb_out.pgm'))).sum())
    print('%s: %d mismatches' % (name, n))
    bad += n
sys.exit(1 if bad else 0)
