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
export create_torso_phantom, TissueIntensities, TissueMask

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
            :public, :Shape, :AdditiveIntensityValue, :MaskingIntensityValue, :draw_pixel!, :idx_bounds, :draw_shape!,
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
include("torso_phantom/tissue_intensities.jl")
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

include("precompile.jl")

function __init__()
    Base.Experimental.register_error_hint(koma_phantom_hint, MethodError)
    return nothing
end

end
