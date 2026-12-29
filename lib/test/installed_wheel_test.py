"""Uses the installed package from a script, outside of the source tree."""

import numpy as np

from geometric_medical_phantoms import GMPLib

lib = GMPLib(num_threads=2)
time, volume = lib.generate_respiratory_signal(2.0, 10.0, 15.0)
assert len(time) == len(volume) == 20

frames = np.array(lib.create_torso_phantom_3d(32, 32, 32, resp_signal=volume))
for n in (1, lib.max_threads):
    lib.num_threads = n
    assert np.array_equal(lib.create_torso_phantom_3d(32, 32, 32, resp_signal=volume), frames)
print("The installed wheel works")
