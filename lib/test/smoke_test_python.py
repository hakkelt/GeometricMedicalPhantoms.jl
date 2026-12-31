#!/usr/bin/env python3
"""
smoke_test_python.py — minimal smoke test for the GeometricMedicalPhantoms Python wrapper.

Usage:
    python smoke_test_python.py [/path/to/build/lib]

The optional argument overrides the default library search path.
"""

import sys
import os

# Allow running directly from lib/test/ without installing the package.
sys.path.insert(0, os.path.join(os.path.dirname(__file__), "..", "python", "src"))

import numpy as np

from geometric_medical_phantoms import (
    GMPLib, AXIS_AXIAL, CardiacPhysiology, RespiratoryPhysiology, SheppLoganIntensities, SheppLoganMask,
    TorsoIntensities, TorsoMask, TubesGeometry, TubesIntensities, TubesMask,
    _find_lib,
)

PASS = "\033[32mPASS\033[0m"
FAIL = "\033[31mFAIL\033[0m"
_failures = []


def check(condition, name, detail=""):
    if condition:
        print(f"[{PASS}] {name}")
    else:
        msg = f"[{FAIL}] {name}" + (f": {detail}" if detail else "")
        print(msg, file=sys.stderr)
        _failures.append(name)


def check_raises(error_type, call, name, message=""):
    try:
        call()
        check(False, f"{name} is rejected")
    except error_type as error:
        check(message in str(error), f"{name} is rejected", f"message: {error}")


lib_path = _find_lib(sys.argv[1] if len(sys.argv) > 1 else None)
lib = GMPLib(lib_path)

# --- version ---
ver = lib.version()
print(f"[version] {ver}")
check(isinstance(ver, str) and len(ver) > 0, "version returns a non-empty string")

# --- Shepp-Logan 3-D ---
phantom = lib.create_shepp_logan_phantom_3d(16, 16, 16)
nonzero = int((phantom != 0).sum())
print(f"[shepp_logan_3d] {nonzero} / {phantom.size} non-zero voxels")
check(phantom.shape == (16, 16, 16), "shepp_logan_3d shape", f"got {phantom.shape}")
check(nonzero > 0, "shepp_logan_3d has non-zero voxels")

# --- Shepp-Logan 2-D ---
sl2d = lib.create_shepp_logan_phantom_2d(32, 32, axis=AXIS_AXIAL)
check(sl2d.shape == (32, 32), "shepp_logan_2d shape", f"got {sl2d.shape}")
print(f"[shepp_logan_2d] first value: {sl2d[0, 0]:.6f}")

# --- Tubes 3-D ---
tg = lib.tubes_geometry_default()
ti = lib.tubes_intensities_default()
tubes = lib.create_tubes_phantom_3d(16, 16, 16, geometry=tg, intensities=ti)
nonzero_t = int((tubes != 0).sum())
print(f"[tubes_3d] {nonzero_t} / {tubes.size} non-zero voxels")
check(tubes.shape == (16, 16, 16), "tubes_3d shape", f"got {tubes.shape}")
check(nonzero_t > 0, "tubes_3d has non-zero voxels")

# --- Signal length ---
n = lib.signal_length(10.0, 50.0)
print(f"[signal_length] 10 s @ 50 Hz -> {n} samples")
check(n == 500, "signal_length", f"expected 500, got {n}")

# --- Respiratory signal ---
t, sig = lib.generate_respiratory_signal(10.0, 50.0, 15.0)
sig_min, sig_max = float(sig.min()), float(sig.max())
print(f"[respiratory] range [{sig_min:.3f}, {sig_max:.3f}] L")
check(len(t) == n and len(sig) == n, "respiratory signal length")
check(1.0 <= sig_min and sig_max <= 5.0, "respiratory signal in expected range [1, 5] L",
      f"got [{sig_min:.3f}, {sig_max:.3f}]")

# --- Cardiac signals ---
tc, lv, rv, la, ra = lib.generate_cardiac_signals(5.0, 200.0, 70.0)
print(f"[cardiac] lv[0]={lv[0]:.1f} mL, rv[0]={rv[0]:.1f} mL, "
      f"la[0]={la[0]:.1f} mL, ra[0]={ra[0]:.1f} mL")
check(10.0 <= lv[0] <= 300.0, "cardiac LV volume in range", f"lv[0]={lv[0]:.1f}")

# --- Static torso 3-D ---
tissue = lib.torso_intensities_default()
torso = lib.create_torso_phantom_3d(16, 16, 16, intensities=tissue)
nonzero_tor = int((torso != 0).sum())
print(f"[torso_3d] {nonzero_tor} / {torso.size} non-zero voxels")
check(torso.shape == (16, 16, 16), "torso_3d shape", f"got {torso.shape}")
check(lib.create_torso_phantom_2d(16, 12).shape == (16, 12), "static torso_2d shape")
check(lib.create_torso_phantom_2d(16, 12, resp_signal=sig[:1]).shape == (16, 12, 1), "torso_2d shape with one frame")
check(nonzero_tor > 0, "torso_3d has non-zero voxels")

# --- Defaults of the Python classes ---
for name, python_default, library_default in (
    ("RespiratoryPhysiology", RespiratoryPhysiology(), lib.respiratory_physiology_default()),
    ("CardiacPhysiology", CardiacPhysiology(), lib.cardiac_physiology_default()),
    ("TorsoIntensities", TorsoIntensities(), lib.torso_intensities_default()),
    ("TubesGeometry", TubesGeometry(), lib.tubes_geometry_default()),
    ("TubesIntensities", TubesIntensities(), lib.tubes_intensities_default()),
    ("CT Shepp-Logan", SheppLoganIntensities.ct_default(), lib.shepp_logan_ct_default()),
    ("MRI Shepp-Logan", SheppLoganIntensities.mri_default(), lib.shepp_logan_mri_default()),
):
    check(python_default == library_default, f"{name} defaults", f"library has {library_default}")

# --- Dynamic torso ---
volumes = dict(cardiac_lv=lv[:4], cardiac_rv=rv[:4], cardiac_la=la[:4], cardiac_ra=ra[:4])
dynamic = lib.create_torso_phantom_3d(16, 16, 16, resp_signal=sig[:200:50], **volumes)
check(dynamic.shape == (16, 16, 16, 4), "dynamic torso_3d shape", f"got {dynamic.shape}")
check(bool((dynamic[..., 0] != dynamic[..., 1]).any()), "dynamic torso_3d changes over time")
# --- Errors ---
for error_type, name, call, message in (
    (ValueError, "signals of different lengths", lambda: lib.create_torso_phantom_2d(16, 16, resp_signal=sig[:3], **volumes), "same non-zero length"),
    (ValueError, "missing chambers", lambda: lib.create_torso_phantom_2d(16, 16, cardiac_lv=lv[:4]), "given together"),
    (ValueError, "sampling frequency of zero", lambda: lib.generate_respiratory_signal(10.0, 0.0, 15.0), "fs must be positive"),
    (ValueError, "signal with too many samples", lambda: lib.generate_respiratory_signal(1.0e9, 1.0e6, 15.0), "too many samples"),
    (RuntimeError, "lung volume of 12 L", lambda: lib.create_torso_phantom_2d(16, 16, resp_signal=[2.4, 12.0]), "between 1.2 and 6.0 L"),
    (RuntimeError, "chamber volumes in liters",
     lambda: lib.create_torso_phantom_3d(8, 8, 8, **{k: v / 1000 for k, v in volumes.items()}), "between 30 and 250 mL"),
    (RuntimeError, "heart rate of zero", lambda: lib.generate_cardiac_signals(1.0, 10.0, 0.0), "heart_rate must be"),
    (RuntimeError, "size of zero", lambda: lib.create_shepp_logan_phantom_3d(0, 8, 8), "positive integers"),
):
    check_raises(error_type, call, name, message)

# --- Masks ---
size = {"3d": (24, 20, 16), "2d": (24, 20)}
fillings = [0.5, 0.75, 1.0]
for dims, n in size.items():
    for phantom, parameters, mask, intensity in (
        ("torso", dict(intensities=TorsoIntensities()), dict(intensities=TorsoMask(lung=True)), 0.08),
        ("tubes", dict(intensities=TubesIntensities(tube_fillings=fillings)),
         dict(intensities=TubesMask(tube_fillings=[False, True, False])), 0.75),
        ("shepp_logan", dict(intensities=SheppLoganIntensities.ct_default()),
         dict(intensities=SheppLoganMask(skull=True)), 2.0),
    ):
        create = getattr(lib, f"create_{phantom}_phantom_{dims}")
        image, selected = create(*n, **parameters), create(*n, **mask)
        check(selected.dtype == bool and selected.any() and np.array_equal(selected, image == np.float32(intensity)),
              f"{phantom}_{dims} mask")
heart = lib.create_torso_phantom_3d(16, 16, 16, resp_signal=sig[:200:50], intensities=TorsoMask(heart=True), **volumes)
check(heart.shape == (16, 16, 16, 4) and bool((heart[..., 0] != heart[..., 1]).any()), "dynamic torso_3d mask")

# --- Result ---
if _failures:
    print(f"\n=== {len(_failures)} smoke test(s) FAILED ===", file=sys.stderr)
    sys.exit(1)
else:
    print("\n=== All Python smoke tests passed ===")
