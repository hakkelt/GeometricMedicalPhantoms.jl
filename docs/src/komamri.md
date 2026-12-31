# MRI Simulation with KomaMRI

[KomaMRI.jl](https://github.com/JuliaHealth/KomaMRI.jl) simulates MRI acquisitions of phantoms that consist of spins. Each spin has a position, MR properties and, optionally, a trajectory. The conversion has two steps:

1. [`torso_spins`](@ref), [`shepp_logan_spins`](@ref) or [`tubes_spins`](@ref) places the spins and computes their motion. This step does not need KomaMRI.
2. [`koma_phantom`](@ref) assigns MR properties to the tissues and creates the KomaMRI `Phantom`. It becomes available when `KomaMRI` or `KomaMRIBase` is loaded.

## Tissue properties

Relaxation times depend on the field strength, so the package has no default values: every tissue needs a [`TissueProperties`](@ref) entry, and leaving one out is an error.

```@example koma
using GeometricMedicalPhantoms
using KomaMRIBase

spins = tubes_spins(64, 64, 16; n_tubes = 3, fov = (10, 10, 4))

water = TissueProperties(ρ = 1.0, T1 = 2.5, T2 = 2.0)
plastic = TissueProperties(ρ = 0.0, T1 = 1.0, T2 = 1.0)  # no signal, so no spins
gel(T1, T2) = TissueProperties(; ρ = 0.95, T1, T2)

props = TubesTissueProperties(
    outer_cylinder = water,
    tube_wall = plastic,
    tube_fillings = [gel(0.3, 0.05), gel(0.8, 0.08), gel(1.4, 0.11)],
)
obj = koma_phantom(spins, props; name = "tubes")
length(obj)
```

A tissue can have a chemical shift in ppm (`shift_ppm`). Its conversion to an off-resonance frequency is the only step that uses the field strength, passed as `koma_phantom(spins, props; B0 = 3.0)`.

## Moving torso

The motion signals are the same as for [`create_torso_phantom`](@ref). The spins also need the time points of the samples:

```@example koma
t, resp = generate_respiratory_signal(4.0, 50.0; respiratory_rate = 15.0)
_, volumes = generate_cardiac_signals(4.0, 50.0; heart_rate = 70.0)

torso = torso_spins(48, 48, 48; respiratory_signal = resp, cardiac_volumes = volumes, time = t)
```

!!! warning "Placeholder values"
    The numbers below only show the syntax. Replace them with values from the literature for your field strength.

```@example koma
soft = TissueProperties(ρ = 0.8, T1 = 1.0, T2 = 0.05)
blood = TissueProperties(ρ = 0.9, T1 = 1.5, T2 = 0.2)
torso_props = TorsoTissueProperties(
    lung = TissueProperties(ρ = 0.2, T1 = 1.2, T2 = 0.05),
    bones = TissueProperties(ρ = 0.3, T1 = 0.5, T2 = 0.05),
    heart = soft, liver = soft, stomach = soft, body = soft,
    vessels_blood = blood, lv_blood = blood, rv_blood = blood, la_blood = blood, ra_blood = blood,
)
obj = koma_phantom(torso, torso_props; name = "torso")
length(obj)
```

The result can be passed to `simulate` of KomaMRI. Computing the motion takes most of the time, and the same `torso` can be converted again with other tissue properties.

### How the motion is represented

[`create_torso_phantom`](@ref) paints overlapping shapes onto a fixed grid in every frame, while a KomaMRI spin belongs to the same tissue throughout. The spins start from the mid-range lung volume and the mean chamber volumes of the signals. Spins at a tissue interface follow the shape whose surface forms the interface, and a harmonic interpolation moves the spins in between.

Instead of one displacement per spin and frame, the motion has up to ten components that add up:

- **Lungs**: displacements at `respiratory_states` volumes of the lung shapes. The time curve is the respiratory signal plus the change of the blood volume in the heart, so this component is also present when only the heart moves.
- **Chambers**: displacements at three sizes of each of the four chambers, with the size of the chamber as the time curve.
- **Heart background**: displacements at the smallest and largest size of the tissue region that encloses the heart.
- **Blood inflow**: for each beating chamber, jumps between the chamber and a reservoir 0.5 m outside the body.

A chamber has enough blood spins for its largest volume, and the surplus waits in the reservoir while the chamber is smaller. The spins that leave are spread evenly over the chamber, so the blood density stays constant. Turn this off with `blood_inflow = false`; the blood signal per volume then rises during contraction.

The memory use therefore hardly depends on the length of the signals.

### Limitations

- **Spin density**: apart from the blood, the number of spins per tissue is constant. The myocardium and the tissue around the heart nearly keep their volumes in the phantom, but the lungs do not, and the spins are unevenly spaced where the tissue between two shapes is thinner than a few voxels. For lung volumes far from the middle of the simulated range, tissue between the lungs and the chest wall can fold over itself.
- **Blood flow**: blood that enters a chamber comes from the reservoir, not from the vessels or the other chambers. It has not been excited by a slice-selective pulse and is brighter than the blood in steady state.
- **Signal length**: the phantom stands still after the last time point, so the signals should cover the whole pulse sequence.
- **Slices**: to simulate a slice, select a slab with `fov` and `center` that is thick enough to contain the tissue moving through the slice.
- **Resolution**: use several spins per image voxel to avoid artifacts from the regular spin grid.
