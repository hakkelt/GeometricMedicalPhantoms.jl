"""Uses the installed package from a script, outside of the source tree."""

from geometric_medical_phantoms import GMPLib

time, volume = GMPLib().generate_respiratory_signal(2.0, 10.0, 15.0)
assert len(time) == len(volume) == 20
print("The installed wheel works")
