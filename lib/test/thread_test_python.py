"""Checks rendering with several threads, and that Ctrl-C still interrupts Python.

Usage: python thread_test_python.py <directory of the library>
"""

import os
import signal
import sys
import time

import numpy as np

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "python", "src"))
from geometric_medical_phantoms import GMPLib, _find_lib

lib = GMPLib(_find_lib(sys.argv[1]), num_threads=4)
assert lib.num_threads == 4

resp = 2.7 + 0.6 * np.sin(0.3 * np.arange(40))


def render(n):
    lib.num_threads = n
    return np.array(lib.create_torso_phantom_3d(32, 32, 32, resp_signal=resp))


reference = render(1)
for i in range(100):
    assert np.array_equal(render(1 + i % 4), reference)

for n in (0, 5):
    try:
        lib.num_threads = n
    except ValueError:
        continue
    raise AssertionError(f"{n} threads are accepted")

for _ in range(3):
    try:
        if sys.platform == "win32":
            signal.raise_signal(signal.SIGINT)
        else:
            os.kill(os.getpid(), signal.SIGINT)
        time.sleep(5)
    except KeyboardInterrupt:
        pass
    else:
        raise AssertionError("Ctrl-C does not interrupt Python")
    try:
        result = render(4)
    except KeyboardInterrupt:
        # On macOS, Julia also reacts to the signal, and Python can see it twice.
        assert sys.platform == "darwin"
        print("Interrupted twice")
        result = render(4)
    assert np.array_equal(result, reference)

print("=== All Python thread tests passed ===")
