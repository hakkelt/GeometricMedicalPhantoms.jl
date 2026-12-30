using Test
using GeometricMedicalPhantoms

const GMP = GeometricMedicalPhantoms

@testset "Input checks" begin
    creators = (create_torso_phantom, create_shepp_logan_phantom, create_tubes_phantom)

    @testset "Size and field of view" begin
        for create in creators
            @test_throws "positive integers" create(0, 8, 8)
            @test_throws "positive integers" create(8, 8, -1)
            @test_throws "positive integers" create(8, 0, :axial)
            for fov in ((10, 10), (10, 10, 0), (10, -1, 10), (10, 10, Inf), (NaN, 10, 10))
                @test_throws "fov must have 3 positive elements" create(8, 8, 8; fov)
            end
            for fov in ((10, 10, 10), (10, 0), [10], (10, NaN))
                @test_throws "fov must have 2 positive elements" create(8, 8, :coronal; fov)
            end
            @test_throws "slice_position must be finite" create(8, 8, :axial; slice_position = NaN)
            @test_throws "axis must be" create(8, 8, :oblique)
            @test create(8, 7, 6; fov = [20, 18.0, 16]) == create(8, 7, 6; fov = (20, 18, 16))
            @test create(8, 7, :sagittal; fov = [20, 18]) == create(8, 7, :sagittal; fov = (20.0, 18.0))
        end
        for spins in (torso_spins, shepp_logan_spins, tubes_spins)
            @test_throws "fov must have 3 positive elements" spins(8, 8, 8; fov = (10, 10, Inf))
            @test_throws "center must have 3 finite elements" spins(8, 8, 8; center = (0, 0, NaN))
        end
    end

    @testset "Motion signals" begin
        volumes = (lv = [100.0, 90.0], rv = [100.0, 90.0], la = [50.0, 55.0], ra = [50.0, 55.0])
        for args in ((8, 8, 8), (8, 8, :axial))
            for field in keys(volumes)
                incomplete = Base.structdiff(volumes, NamedTuple{(field,)})
                @test_throws "must have the fields" create_torso_phantom(args...; cardiac_volumes = incomplete)
            end
            for value in (0.0, -1.0, NaN, Inf)
                wrong = merge(volumes, (ra = [50.0, value],))
                @test_throws "finite and positive" create_torso_phantom(args...; cardiac_volumes = wrong)
            end
            @test_throws "same length" create_torso_phantom(args...; cardiac_volumes = merge(volumes, (rv = [100.0],)))
            @test_throws "respiratory signal must be finite" create_torso_phantom(args...; respiratory_signal = [2.5, NaN])
        end
    end

    @testset "Signal generators" begin
        for generate in (generate_respiratory_signal, generate_cardiac_signals)
            for value in (0.0, -1.0, NaN, Inf)
                @test_throws "duration must be positive" generate(value, 10.0, 60.0)
                @test_throws "fs must be positive" generate(10.0, value, 60.0)
                @test_throws "rate" generate(10.0, 10.0, value)
            end
            @test_throws "at least one sample" generate(0.05, 10.0, 60.0)
            t, _ = generate(0.1, 10.0, 60.0)
            @test t isa Vector{Float64}
            @test t == [0.0]
        end
        _, single = generate_respiratory_signal(1.0, 1.0, 15.0)
        @test single ≈ [2.7]
        @test_throws "minL <= maxL" generate_respiratory_signal(; physiology = RespiratoryPhysiology(minL = 4.0))
        @test_throws "chamber volumes" generate_cardiac_signals(; physiology = CardiacPhysiology(lv_esv = 200.0))
        @test_throws "chamber volumes" generate_cardiac_signals(; physiology = CardiacPhysiology(la_min = 0.0))
        @test_throws "s_frac_base" generate_cardiac_signals(; physiology = CardiacPhysiology(s_frac_base = 1.0))
    end

    @testset "Tubes" begin
        for (tg, message) in (
                (TubesGeometry(outer_radius = 0), "outer_radius and outer_height"),
                (TubesGeometry(outer_height = Inf), "outer_radius and outer_height"),
                (TubesGeometry(tubes_height_fraction = 1.1), "tubes_height_fraction"),
                (TubesGeometry(tube_wall_thickness = -0.01), "must not be negative"),
                (TubesGeometry(gap_fraction = NaN), "must not be negative"),
                (TubesGeometry(gap_fraction = 2), "leaves no room"),
            )
            @test_throws message create_tubes_phantom(8, 8, 8; tg)
            @test_throws message create_tubes_phantom(8, 8, :axial; tg)
            @test_throws message tubes_spins(8, 8, 8; tg)
        end
        @test_throws "at least one element" create_tubes_phantom(8, 8, 8; ti = TubesIntensities(tube_fillings = Float64[]))
        @test_throws "vector of intensities is empty" create_tubes_phantom(8, 8, 8; ti = TubesIntensities{Float64}[])
    end

    @testset "Axes of the drawing functions" begin
        ax, short = range(-1, 1, length = 8), range(-1, 1, length = 7)
        shapes = (
            Ellipsoid(0, 0, 0, 1, 1, 1, 1.0), SuperEllipsoid(0, 0, 0, 1, 1, 1, (2.0, 2.0, 2.0), 1.0),
            RotatedEllipsoid(0, 0, 0, 1, 1, 1, 0.1, 0, 0, 1.0), CylinderZ(0, 0, 0, 1, 1, 1.0),
            CylinderY(0, 0, 0, 1, 1, 1.0), CylinderX(0, 0, 0, 1, 1, 1.0),
        )
        for shape in shapes
            for axs in ((short, ax, ax), (ax, short, ax), (ax, ax, short))
                @test_throws "lengths of the axes" draw!(zeros(8, 8, 8), axs..., shape)
            end
            for image in (zeros(7, 8), zeros(8, 7))
                @test_throws "lengths of the axes" draw!(image, ax, ax, 0.0, shape)
            end
        end
        @test_throws ArgumentError GMP.get_rotation_matrix(0.0, 0.0, 0.0, :oblique)
    end
end
