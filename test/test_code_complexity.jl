using CodeComplexity
using GeometricMedicalPhantoms
using Test

# Definitions that may exceed the default limit of a metric. Keyword arguments count as arguments too.
const COMPLEXITY_EXCEPTIONS = (
    CyclomaticComplexity() => ["parse_npy", "read_npy_signal", "setup_and_validate_motion_signals"],
    CognitiveComplexity() => ["setup_and_validate_motion_signals", "write_tiff"],
    ArgumentCountComplexity() => [
        "CylinderX", "CylinderY", "CylinderZ", "Ellipsoid", "RotatedEllipsoid", "SpinPhantom", "SuperEllipsoid",
        "_create_shepp_logan_2d", "_create_torso_phantom_2d", "_render_torso_phantom_2d", "_render_tubes_slice",
        "_render_tubes_slice_impl", "_render_tubes_volume", "create_shepp_logan_phantom", "create_torso_phantom",
        "create_tubes_phantom", "draw_3D_torso_phantom!", "draw_lungs!", "save_output", "shepp_logan_2d",
        "shepp_logan_spins", "solve_displacement!", "spin_phantom", "torso_2d", "torso_3d", "torso_spins",
        "tubes_2d", "tubes_3d", "tubes_spins",
    ],
)

@testset "Code complexity: $(nameof(typeof(metric)))" for (metric, exceptions) in COMPLEXITY_EXCEPTIONS
    root = pkgdir(GeometricMedicalPhantoms)
    directories = joinpath.(root, ["src", "ext", joinpath("lib", "src"), joinpath("app", "src")])
    files = reduce(vcat, check_measure.(Ref(metric), directories; throw_on_violation = false))
    over_limit = [f.name => "$(relpath(file.path, root)):$(f.line), value $(f.value)" for file in files for f in file.functions]
    @test filter(p -> first(p) ∉ exceptions, over_limit) == []
    # Exceptions that are not needed anymore must be removed from the list.
    @test setdiff(exceptions, first.(over_limit)) == []
end
