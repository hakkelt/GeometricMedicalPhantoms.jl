# API Reference

Complete reference for all public functions and types in GeometricMedicalPhantoms.

```@docs
GeometricMedicalPhantoms
```

## Shepp-Logan Phantom

Everything related to the Shepp-Logan phantom.

```@docs
create_shepp_logan_phantom
CTSheppLoganIntensities
MRISheppLoganIntensities
SheppLoganIntensities
SheppLoganMask
```

## Torso Phantom

Everything related to the Torso phantom, including physiological motion.

```@docs
create_torso_phantom
TorsoIntensities
TorsoMask
RespiratoryPhysiology
generate_respiratory_signal
CardiacPhysiology
generate_cardiac_signals
```

## Tubes Phantom

Everything related to the Tubes phantom.

```@docs
create_tubes_phantom
TubesGeometry
TubesIntensities
TubesMask
```

## Spin Phantoms and KomaMRI

Phantoms made of spins with trajectories, for MRI simulation. See [MRI Simulation with KomaMRI](komamri.md).

```@docs
torso_spins
shepp_logan_spins
tubes_spins
SpinPhantom
SpinMotion
koma_phantom
TissueProperties
TorsoTissueProperties
SheppLoganTissueProperties
TubesTissueProperties
```

## Geometric Primitives

Building blocks for custom phantoms.

### Ellipsoids
```@docs
Ellipsoid
SuperEllipsoid
RotatedEllipsoid
```

### Cylinders
```@docs
CylinderX
CylinderY
CylinderZ
Cylinder
```

### Drawing
```@docs
draw!
```

## Extending the Package

These names are public but not exported. Import them, for example with `using GeometricMedicalPhantoms: draw_shape!`. The guides on [geometry primitives](advanced/primitives.md) and [custom phantoms](advanced/custom_phantoms.md) show how to use them.

```@docs
GeometricMedicalPhantoms.Shape
GeometricMedicalPhantoms.AdditiveIntensityValue
GeometricMedicalPhantoms.MaskingIntensityValue
GeometricMedicalPhantoms.draw_shape!
GeometricMedicalPhantoms.DrawContext3D
GeometricMedicalPhantoms.DrawContext2D
GeometricMedicalPhantoms.rotate_coronal
GeometricMedicalPhantoms.rotate_sagittal
GeometricMedicalPhantoms.idx_range
GeometricMedicalPhantoms.draw_pixel!
GeometricMedicalPhantoms.AbstractTissueProperties
```

## Validation

```@docs
GeometricMedicalPhantoms.count_voxels
GeometricMedicalPhantoms.calculate_volume
```
