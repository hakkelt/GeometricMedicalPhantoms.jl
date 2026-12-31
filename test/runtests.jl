using Test

@testset "GeometricMedicalPhantoms.jl" begin
    # Unit tests for geometries
    include("test_draw.jl")
    include("test_cylinder.jl")
    include("test_superellipsoid.jl")
    include("test_rotated_ellipsoid.jl")
    include("test_slices.jl")

    # Tests for phantoms
    include("test_intensities.jl")
    include("test_phantom_types.jl")
    include("test_input_checks.jl")
    include("test_shepp_logan.jl")
    include("test_tubes_phantom.jl")
    include("test_generate_respiratory_signal.jl")
    include("test_generate_cardiac_signals.jl")
    include("test_create_torso_phantom_2D.jl")
    include("test_create_torso_phantom_3D.jl")
    include("test_torso_motion.jl")
    include("test_supersample.jl")
    include("test_spins.jl")
    include("test_koma_extension.jl")

    # Quality assurance tests
    include("test_generic_axes.jl")
    include("test_aqua.jl")
    include("test_explicit_imports.jl")
    include("test_jet.jl")
    include("test_code_complexity.jl")
end
