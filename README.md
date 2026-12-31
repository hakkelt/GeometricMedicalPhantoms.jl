# GeometricMedicalPhantoms.jl

<a href="https://hakkelt.github.io/GeometricMedicalPhantoms.jl/stable/"><img src="https://img.shields.io/badge/docs-stable-blue.svg"></a>
<a href="https://juliahub.com/ui/Packages/General/GeometricMedicalPhantoms"><img src="https://juliahub.com/docs/General/GeometricMedicalPhantoms/stable/version.svg"></a>
<a href="https://github.com/hakkelt/GeometricMedicalPhantoms.jl/actions/workflows/CI.yml?query=branch%3Amaster"><img src="https://github.com/hakkelt/GeometricMedicalPhantoms.jl/actions/workflows/CI.yml/badge.svg?branch=master"></a>
<a href="https://github.com/hakkelt/GeometricMedicalPhantoms.jl/actions/workflows/cli-tests.yml?query=branch%3Amaster"><img src="https://github.com/hakkelt/GeometricMedicalPhantoms.jl/actions/workflows/cli-tests.yml/badge.svg?branch=master"></a>
<a href="https://codecov.io/gh/hakkelt/GeometricMedicalPhantoms.jl"><img src="https://codecov.io/gh/hakkelt/GeometricMedicalPhantoms.jl/branch/master/graph/badge.svg"></a>
<a href="https://github.com/JuliaTesting/Aqua.jl"><img src="https://img.shields.io/badge/Aqua.jl-%F0%9F%8C%A2-aqua.svg"></a>
<a href="https://github.com/aviatesk/JET.jl"><img src="https://img.shields.io/badge/%F0%9F%9B%A9%EF%B8%8F_tested_with-JET.jl-233f9a"></a>
<a href="https://github.com/fredrikekre/Runic.jl"><img src="https://img.shields.io/badge/code_style-%E1%9A%B1%E1%9A%A2%E1%9A%BE%E1%9B%81%E1%9A%B2-black"></a>
<a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-brightgreen.svg?style=flat"></a>

**GeometricMedicalPhantoms.jl** provides schematic digital phantoms for medical imaging research. Built on precise geometric primitives, these phantoms enable simulation of CT or MRI acquisition, reconstruction algorithm development, and validation of motion correction techniques.

## Features

- **Standard Phantoms**: Shepp-Logan (2D/3D), anatomical Torso phantom, geometric Tubes phantom
- **Physiological Motion**: Cardiac and respiratory motion simulation
- **Flexible Geometry**: Ellipsoids, cylinders, and custom primitives with masking/additive modes
- **Easy Customization**: Control tissue intensities, FOV, resolution, and motion parameters
- **MRI Simulation**: Conversion to [KomaMRI.jl](https://github.com/JuliaHealth/KomaMRI.jl) phantoms, including the respiratory and cardiac motion of the torso
- **High Performance**: Multi-threaded rendering with efficient memory usage

## Installation

```julia
using Pkg
Pkg.add("GeometricMedicalPhantoms")

# Optionally, for the plots and animations below:
Pkg.add(["MIRTjim", "Plots", "FileIO", "ImageIO", "ImageMagick"])
```

## Quick Start

Here's a typical workflow:

```julia
using GeometricMedicalPhantoms
using MIRTjim: jim
using Plots
```

### Shepp-Logan Phantom

```julia
# Create a Shepp-Logan phantom (2D axial slice)
phantom_2d = create_shepp_logan_phantom(256, 256, :axial) # Shape: (256, 256)

# Visualize it
jim(phantom_2d; title="Shepp-Logan Phantom", clim=(0.95, 1.05), yflip=false)
```

![Shepp-Logan phantom axial slice](https://hakkelt.github.io/GeometricMedicalPhantoms.jl/stable/index_shepp_logan.png)

### Dynamic Torso Phantom

```julia
# Create a Torso phantom animation with respiratory and cardiac motion
using FileIO

duration = 2.0           # seconds
fs = 12.0                # frames per second
respiratory_rate = 12.0  # breaths per minute
heart_rate = 72.0        # beats per minute

_, resp_liters = generate_respiratory_signal(duration, fs; respiratory_rate)
_, cardiac_volumes = generate_cardiac_signals(duration, fs; heart_rate)

torso_4d = create_torso_phantom(350, 350, :coronal; # Shape: (350, 350, 24) - spatial + temporal
    respiratory_signal=resp_liters,
    cardiac_volumes)

nt = length(resp_liters)
max_val = maximum(abs.(torso_4d))

frames_coronal_temporal = zeros(UInt8, 350, 350, nt)
for i in 1:nt
    slice = reverse(abs.(torso_4d[:, :, i])', dims=1)
    frames_coronal_temporal[:, :, i] = map(x -> UInt8(round(clamp(x / max_val, 0, 1) * 255)), slice)
end

save("index_torso.gif", frames_coronal_temporal, fps=fs)
```

![Torso phantom animation coronal slice](https://hakkelt.github.io/GeometricMedicalPhantoms.jl/stable/index_torso.gif)

### Tubes Phantom

```julia
# Create a validation phantom
tubes = create_tubes_phantom(256, 256, 256) # Shape: (256, 256, 256) - 3D volume with multiple tubes of varying intensities

jim(tubes[:, :, div(end, 2)]; title="Tubes Phantom (Middle Slice)")
```

![Tubes phantom middle slice](https://hakkelt.github.io/GeometricMedicalPhantoms.jl/stable/index_tubes.png)

### MRI Simulation with KomaMRI

```julia
using KomaMRIBase # or KomaMRI

t, resp = generate_respiratory_signal(5.0, 50.0; respiratory_rate = 15.0)
_, volumes = generate_cardiac_signals(5.0, 50.0; heart_rate = 70.0)
spins = torso_spins(64, 64, 64; respiratory_signal=resp, cardiac_volumes=volumes, time=t)

# Placeholders: replace them with values from the literature for your field strength
soft = TissueProperties(ρ = 0.8, T1 = 1.0, T2 = 0.05)
blood = TissueProperties(ρ = 0.9, T1 = 1.5, T2 = 0.2)
props = TorsoTissueProperties(
    lung = TissueProperties(ρ = 0.2, T1 = 1.2, T2 = 0.05),
    bones = TissueProperties(ρ = 0.3, T1 = 0.5, T2 = 0.05),
    heart = soft, liver = soft, stomach = soft, body = soft,
    vessels_blood = blood, lv_blood = blood, rv_blood = blood, la_blood = blood, ra_blood = blood,
)
obj = koma_phantom(spins, props)
```

See the [KomaMRI guide](https://hakkelt.github.io/GeometricMedicalPhantoms.jl/stable/komamri/) for the tissue properties and the limitations of the motion model.

## Documentation

For comprehensive guides, API reference, and advanced examples, see the [full documentation](https://hakkelt.github.io/GeometricMedicalPhantoms.jl/stable/).

Version 2.0 changes the images of torso and tubes phantoms. See [Changes from 1.0 to 2.0](https://hakkelt.github.io/GeometricMedicalPhantoms.jl/stable/changes_v2/) before upgrading.

## Citation

If you use this package in your research, please cite:

```bibtex
@software{tamas_hakkel_2026_19461972,
  author       = {Tamás Hakkel},
  title        = {hakkelt/GeometricMedicalPhantoms.jl: v1.0.2-1},
  month        = apr,
  year         = 2026,
  publisher    = {Zenodo},
  version      = {v1.0.2-1},
  doi          = {10.5281/zenodo.19461972},
  url          = {https://doi.org/10.5281/zenodo.19461972},
  swhid        = {swh:1:dir:4402e23a71319a2854f1e93eafd05df4a75e8b4c
                   ;origin=https://doi.org/10.5281/zenodo.19339656;vi
                   sit=swh:1:snp:ad70034e91f38ca8087ebe3bc72a2689ed2a
                   ba74;anchor=swh:1:rel:a58ceac174b8e70a21543b52ae62
                   7327cbd4497e;path=hakkelt-
                   GeometricMedicalPhantoms.jl-65388a8
                  },
}
```

## Contributing

Contributions are welcome! Please feel free to submit issues or pull requests.

## License

MIT License - see [LICENSE](LICENSE) for details.
