# geometric-medical-phantoms

Python bindings for the [GeometricMedicalPhantoms](https://github.com/hakkelt/GeometricMedicalPhantoms.jl)
shared library — a Julia-based toolkit for generating synthetic MRI/CT phantoms.

## Supported phantoms

- **Shepp-Logan** — classic ellipsoid head phantom (CT and MRI variants)
- **Tubes** — cylindrical quality-control phantom
- **Torso** — anatomically-motivated torso with respiratory and cardiac motion

## Requirements

- Python ≥ 3.9
- NumPy ≥ 1.20
- Linux (x86-64 or ARM64) with glibc 2.28 or newer, macOS 11 or newer, or Windows x86-64

On other systems, only the wrapper is installed, and the library has to be
[built from source](https://hakkelt.github.io/GeometricMedicalPhantoms.jl/stable/bindings/python/#From-source).

## Installation

```sh
pip install geometric-medical-phantoms
```

The package contains the compiled library. Julia is not needed.

## Quick start

```python
from geometric_medical_phantoms import GMPLib

lib = GMPLib()

# Shepp-Logan 3-D phantom
ti = lib.shepp_logan_ct_default()
phantom = lib.create_shepp_logan_phantom_3d(128, 128, 128, ti)
# phantom is a (128, 128, 128) float32 numpy array in Fortran (column-major) order

# Respiratory signal
phys = lib.respiratory_physiology_default()
t, sig = lib.generate_respiratory_signal(60.0, 50.0, 15.0, phys)

# Dynamic torso phantom (4-D cine)
torso = lib.create_torso_phantom_3d(64, 64, 64, resp_signal=sig[:50])
# torso.shape == (64, 64, 64, 50)
```

## Documentation

Full API reference and usage guides are available at
<https://hakkelt.github.io/GeometricMedicalPhantoms.jl>.

## License

MIT — see [LICENSE](https://github.com/hakkelt/GeometricMedicalPhantoms.jl/blob/master/LICENSE). The wheels also contain
the Julia runtime and its libraries, whose
[licenses](https://github.com/hakkelt/GeometricMedicalPhantoms.jl/tree/master/lib/licenses) are in the directory
`geometric_medical_phantoms/lib/licenses` of the installed package.
