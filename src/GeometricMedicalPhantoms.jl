"""
Geometric phantoms for medical imaging, in particular for experiments with MRI and CT reconstruction.

- [`create_shepp_logan_phantom`](@ref), [`create_torso_phantom`](@ref) and [`create_tubes_phantom`](@ref) render volumes
  and slices.
- [`generate_respiratory_signal`](@ref) and [`generate_cardiac_signals`](@ref) simulate the breathing and the heartbeat
  that move the torso phantom.
- [`torso_spins`](@ref), [`shepp_logan_spins`](@ref) and [`tubes_spins`](@ref) create phantoms made of spins, which
  [`koma_phantom`](@ref) converts for MRI simulations with KomaMRI.
- [`draw!`](@ref) draws shapes such as [`Ellipsoid`](@ref) and [`Cylinder`](@ref) into an array, to build custom phantoms.

# Example
```julia
using GeometricMedicalPhantoms

image = create_shepp_logan_phantom(256, 256, :axial)
volume = create_torso_phantom(128, 128, 128)
```
"""
module GeometricMedicalPhantoms

using Polyester: @batch

# Export geometric primitives
export Ellipsoid, SuperEllipsoid, RotatedEllipsoid
export CylinderZ, CylinderY, CylinderX, Cylinder

# Export drawing functions
export draw!

# Export physiological signal generation functions and structs
export generate_respiratory_signal, RespiratoryPhysiology
export generate_cardiac_signals, CardiacPhysiology

# Export torso phantom functions and structs
export create_torso_phantom, TorsoIntensities, TorsoMask

# Export Shepp-Logan phantom functions and structs
export create_shepp_logan_phantom, SheppLoganIntensities, SheppLoganMask, CTSheppLoganIntensities, MRISheppLoganIntensities

# Export tubes phantom functions and structs
export create_tubes_phantom, TubesGeometry, TubesIntensities, TubesMask

# Export spin phantoms and their conversion to KomaMRI
export SpinPhantom, SpinMotion, torso_spins, shepp_logan_spins, tubes_spins, koma_phantom
export TissueProperties, TorsoTissueProperties, SheppLoganTissueProperties, TubesTissueProperties

# The interface for custom shapes and phantoms, and tools to validate phantoms. The `public` keyword is a syntax
# error before Julia 1.11.
@static if VERSION >= v"1.11"
    eval(
        Expr(
            :public, :Shape, :AdditiveIntensityValue, :MaskingIntensityValue, :draw_pixel!, :idx_range, :draw_shape!,
            :DrawContext2D, :DrawContext3D, :rotate_coronal, :rotate_sagittal, :AbstractTissueProperties,
            :count_voxels, :calculate_volume
        )
    )
end

include("input_checks.jl")
include("geometries/utils.jl")
include("geometries/ellipsoid.jl")
include("geometries/superellipsoid.jl")
include("geometries/rotated_ellipsoid.jl")
include("geometries/cylinder.jl")
include("physiological_signals/respiratory_signals.jl")
include("physiological_signals/cardiac_signals.jl")
include("torso_phantom/intensities.jl")
include("torso_phantom/motion_calculations.jl")
include("torso_phantom/geometry_definitions.jl")
include("torso_phantom/create_2D_torso_phantom.jl")
include("torso_phantom/create_3D_torso_phantom.jl")
include("torso_phantom/validation.jl")
include("shepp_logan/intensities.jl")
include("shepp_logan/geometry_definitions.jl")
include("shepp_logan/create_phantom.jl")
include("tubes_phantom/intensities.jl")
include("tubes_phantom/geometry_definitions.jl")
include("tubes_phantom/create_phantom.jl")
include("masks.jl")

include("spins/tissue_properties.jl")
include("spins/spin_phantom.jl")
include("spins/static_spins.jl")
include("spins/displacement_field.jl")
include("spins/blood_inflow.jl")
include("spins/torso_spins.jl")

# The numbers of voxels can be of any integer type. The other methods use `Int`.
for create in (:create_torso_phantom, :create_shepp_logan_phantom, :create_tubes_phantom)
    @eval $create(nx::Integer, ny::Integer, axis::Symbol; kwargs...) = $create(Int(nx), Int(ny), axis; kwargs...)
end
for create in (
        :create_torso_phantom, :create_shepp_logan_phantom, :create_tubes_phantom, :torso_spins, :shepp_logan_spins, :tubes_spins,
    )
    @eval $create(nx::Integer, ny::Integer, nz::Integer; kwargs...) = $create(Int(nx), Int(ny), Int(nz); kwargs...)
end

include("precompile.jl")

function __init__()
    Base.Experimental.register_error_hint(koma_phantom_hint, MethodError)
    return nothing
end

end
