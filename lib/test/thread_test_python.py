"""Checks rendering with several threads, and that Ctrl-C still interrupts Python.

Usage: python thread_test_python.py [directory of the library]

Without the directory, it tests the library of the installed package.
"""

import os
import signal
import subprocess
import sys
import time

import numpy as np

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "python", "src"))
from geometric_medical_phantoms import GMPLib, TorsoMask, _find_lib

directory = [a for a in sys.argv[1:] if a != "--console"]
lib_path = _find_lib(*directory)
lib = GMPLib(lib_path, max_threads=4)
assert (lib.num_threads, lib.max_threads) == (1, 4)

resp = 2.7 + 0.6 * np.sin(0.3 * np.arange(40))


def render(n, intensities=None):
    lib.num_threads = n
    return lib.create_torso_phantom_3d(32, 32, 32, resp_signal=resp, intensities=intensities)


reference = render(1)

if "--console" in sys.argv:
    # Runs in its own console, where Ctrl-C reaches only this process.
    try:
        os.kill(0, signal.CTRL_C_EVENT)
        time.sleep(10)
    except KeyboardInterrupt:
        sys.exit(0 if np.array_equal(render(4), reference) else 2)
    sys.exit(3)

for i in range(100):
    assert np.array_equal(render(1 + i % 4), reference)

masks = [render(n, TorsoMask(heart=True)) for n in (1, 4)]
assert masks[0].any() and np.array_equal(*masks)

for n in (0, 5):
    try:
        lib.num_threads = n
    except ValueError:
        continue
    raise AssertionError(f"{n} threads are accepted")

assert GMPLib(lib_path, num_threads=3, max_threads=4).num_threads == 3
for arguments in ({"max_threads": 5}, {"max_threads": 0}, {"num_threads": 5}):
    try:
        GMPLib(lib_path, **arguments)
    except ValueError:
        continue
    raise AssertionError(f"{arguments} is accepted")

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
        equal = np.array_equal(render(4), reference)
    except KeyboardInterrupt:
        # On macOS, Julia also reacts to the signal, and Python can see it twice.
        assert sys.platform == "darwin"
        print("Interrupted twice")
        equal = np.array_equal(render(4), reference)
    assert equal

if sys.platform == "win32":
    child = subprocess.run(
        [sys.executable, __file__, *directory, "--console"], creationflags=subprocess.CREATE_NEW_CONSOLE, timeout=60
    )
    assert child.returncode == 0, f"Ctrl-C in a console: exit code {child.returncode}"

print("=== All Python thread tests passed ===")
