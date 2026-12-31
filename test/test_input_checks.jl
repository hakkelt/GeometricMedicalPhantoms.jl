using Test
using GeometricMedicalPhantoms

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
            for (field, values) in ((:ra, (0.0, 0.05, 9.0, 101.0, NaN, Inf)), (:lv, (29.0, 251.0)))
                for value in values
                    wrong = merge(volumes, NamedTuple{(field,)}(([50.0, value],)))
                    @test_throws "between 30 and 250 mL" create_torso_phantom(args...; cardiac_volumes = wrong)
                end
            end
            for value in (1.1, 6.1, 2700.0, NaN)
                @test_throws "between 1.2 and 6.0 L" create_torso_phantom(args...; respiratory_signal = [2.5, value])
            end
            @test_throws "same length" create_torso_phantom(args...; cardiac_volumes = merge(volumes, (rv = [100.0],)))
        end
    end

    @testset "Signal generators" begin
        for (generate, rate) in ((generate_respiratory_signal, :respiratory_rate), (generate_cardiac_signals, :heart_rate))
            for value in (0.0, -1.0, NaN, Inf)
                @test_throws "duration must be positive" generate(value, 10.0)
                @test_throws "fs must be positive" generate(10.0, value)
                @test_throws string(rate, " must be") generate(10.0, 10.0; rate => value)
            end
            @test_throws "at least one sample" generate(0.05, 10.0)
            t, _ = generate(0.1, 10.0)
            @test t isa Vector{Float64}
            @test t == [0.0]
        end
        # The product of duration and fs is not always exact.
        for fs in (5, 10, 12, 20, 24, 25, 30, 50, 60, 100, 1000), n in 1:120
            @test length(GeometricMedicalPhantoms.signal_times(n / fs, fs)) == n
            @test length(GeometricMedicalPhantoms.signal_times((n + 0.5) / fs, fs)) == n
        end
        @test length(first(generate_respiratory_signal(1.2, 10))) == 12
        @test length(first(generate_respiratory_signal(1.2f0, 10.0f0))) == 12
        _, single = generate_respiratory_signal(1.0, 1.0; respiratory_rate = 15.0)
        @test single ≈ [2.7]
        @test_throws "min_volume <= max_volume" RespiratoryPhysiology(min_volume = 4.0)
        @test_throws "chamber volumes" CardiacPhysiology(lv_esv = 200.0)
        @test_throws "chamber volumes" CardiacPhysiology(la_min = 0.0)
        @test_throws "s_frac_base" CardiacPhysiology(s_frac_base = 1.0)
    end

    @testset "Tubes" begin
        for (parameters, message) in (
                ((; outer_radius = 0), "outer_radius and outer_height"),
                ((; outer_height = Inf), "outer_radius and outer_height"),
                ((; tubes_height_fraction = 1.1), "tubes_height_fraction"),
                ((; tube_wall_thickness = -0.01), "must not be negative"),
                ((; gap_fraction = NaN), "must not be negative"),
            )
            @test_throws message TubesGeometry(; parameters...)
        end
        geometry = TubesGeometry(gap_fraction = 2)
        for create in (create_tubes_phantom, tubes_spins)
            @test_throws "leaves no room" create(8, 8, 8; geometry)
        end
        @test_throws "leaves no room" create_tubes_phantom(8, 8, :axial; geometry)
        @test_throws "at least one element" TubesIntensities(tube_fillings = Float64[])
        @test_throws "vector of intensities is empty" create_tubes_phantom(8, 8, 8; intensities = TubesIntensities{Float64}[])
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
    end

    @testset "Spacing of the axes" begin
        ax = range(-1, 1, length = 8)
        shape = Ellipsoid(0, 0, 0, 0.7, 0.8, 0.9, 1.0)
        uneven = [-1.0, -0.9, -0.3, -0.1, 0.1, 0.3, 0.8, 1.0]
        for wrong in (reverse(ax), collect(reverse(ax)), uneven, zeros(8), fill(NaN, 8))
            for axs in ((wrong, ax, ax), (ax, wrong, ax), (ax, ax, wrong))
                @test_throws "evenly spaced and increasing" draw!(zeros(8, 8, 8), axs..., shape)
            end
            @test_throws "evenly spaced and increasing" draw!(zeros(8, 8), ax, wrong, 0.0, shape)
        end
        draw(axs...) = (image = zeros(map(length, axs)); draw!(image, axs..., shape); image)
        for T in (Float32, Float64)
            @test draw(T.(collect(ax)), T.(ax), ax) == draw(ax, ax, ax)
        end
        @test draw(ax, ax, [0.0]) == draw(ax, ax, 0.0:0.0)
        @test any(!iszero, draw(ax, ax, [0.0]))
    end

    @testset "Element type of the phantom" begin
        for create in creators, args in ((8, 8, 8), (8, 8, :axial))
            @test_throws "floating-point element type" create(args...; eltype = Int)
        end
        for (create, intensities) in (
                (create_torso_phantom, TorsoIntensities(lung = 1im)),
                (create_shepp_logan_phantom, SheppLoganIntensities(skull = 1im)),
                (create_tubes_phantom, TubesIntensities(tube_fillings = [0.5, 1im])),
            )
            @test_throws "complex element type" create(8, 8, 8; intensities)
            @test create(8, 8, 8; intensities, eltype = ComplexF32) isa Array{ComplexF32, 3}
        end
        whole = TorsoIntensities((1:11)...)
        @test create_torso_phantom(16, 16, 16; intensities = whole, eltype = Int16) ==
            create_torso_phantom(16, 16, 16; intensities = whole)
    end

    @testset "Unknown parts of masks" begin
        for (mask, part) in ((TorsoMask, "stomach"), (SheppLoganMask, "extra_1"), (TubesMask, "tube_wall"))
            @test_throws "no part `lungs`" mask(lungs = true)
            @test_throws part mask(lungs = true)
        end
    end

    @testset "Spins" begin
        dx, t = zeros(2, 3), [0.0, 1.0]
        motion = SpinMotion(dx, dx, dx, t, t)
        @test motion isa SpinMotion{Float64}
        @test repr(motion) == "SpinMotion{Float64}(2 spins, 3 states, 2 time points)"
        @test_throws "same size" SpinMotion(dx, zeros(2, 2), dx, t, t)
        @test_throws "same length" SpinMotion(dx, dx, dx, t, [0.0])

        spins = SpinPhantom(t, t, t, [1, 2], [:a, :b], [motion])
        @test spins isa SpinPhantom{Float64}
        @test length(spins) == 2
        @test_throws "every spin" SpinPhantom(t, [0.0], t, [1, 2], [:a, :b], [motion])
        @test_throws "indices of tissue_names" SpinPhantom(t, t, t, [1, 3], [:a, :b], [motion])
        @test_throws "one row" SpinPhantom([0.0], [0.0], [0.0], [1], [:a], [motion])
    end

    @testset "Integer sizes" begin
        n = Int32(8)
        for create in creators
            @test create(n, 8, n) == create(8, 8, 8)
            @test create(n, n, :coronal) == create(8, 8, :coronal)
        end
        for create in (torso_spins, shepp_logan_spins, tubes_spins)
            @test create(n, n, n).x == create(8, 8, 8).x
        end
    end
end
