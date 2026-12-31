using Test
using GeometricMedicalPhantoms

@testset "Tubes Phantom" begin

    @testset "3D phantom generation - default" begin
        # Test basic 3D phantom creation with default parameters
        phantom = create_tubes_phantom(64, 64, 64)
        @test size(phantom) == (64, 64, 64)
        @test eltype(phantom) == Float32
        @test all(phantom .>= 0.0)
        @test all(phantom .<= 1.0)
        # Default has 6 tubes arranged in outer cylinder
        @test maximum(phantom) > 0.0
    end

    @testset "3D phantom generation - custom FOV" begin
        # Test with custom FOV
        phantom = create_tubes_phantom(64, 64, 64; fov = (20.0, 20.0, 20.0))
        @test size(phantom) == (64, 64, 64)
        @test eltype(phantom) == Float32
    end

    @testset "3D phantom generation - single tube" begin
        # Test with single tube (always feasible)
        ti = TubesIntensities(outer_cylinder = 0.25, tube_wall = 0.0, tube_fillings = [0.5])
        phantom = create_tubes_phantom(64, 64, 64; intensities = ti)
        @test size(phantom) == (64, 64, 64)
        # Maximum should be at least 0.25 (outer cylinder) or 0.5 (tube filling)
        @test maximum(phantom) >= 0.2
    end

    @testset "3D phantom generation - three tubes" begin
        # Test with 3 tubes (feasible with default geometry)
        ti = TubesIntensities(outer_cylinder = 0.25, tube_wall = 0.0, tube_fillings = [0.2, 0.5, 0.9])
        phantom = create_tubes_phantom(64, 64, 64; intensities = ti)
        @test size(phantom) == (64, 64, 64)
        @test maximum(phantom) >= 0.8
    end

    @testset "3D phantom - larger geometry" begin
        # Test with larger outer_radius and outer_height
        tg = TubesGeometry(outer_radius = 0.6, outer_height = 1.2)
        ti = TubesIntensities(outer_cylinder = 0.25, tube_wall = 0.0, tube_fillings = [0.5])
        phantom = create_tubes_phantom(64, 64, 64; geometry = tg, intensities = ti)
        @test size(phantom) == (64, 64, 64)
    end

    @testset "2D phantom - axial slice" begin
        # Test axial slice generation
        phantom_2d = create_tubes_phantom(64, 64, :axial)
        @test size(phantom_2d) == (64, 64)
        @test eltype(phantom_2d) == Float32
        @test all(phantom_2d .>= 0.0)
        @test all(phantom_2d .<= 1.0)
    end

    @testset "2D phantom - coronal slice" begin
        # Test coronal slice generation
        phantom_2d = create_tubes_phantom(64, 64, :coronal)
        @test size(phantom_2d) == (64, 64)
        @test eltype(phantom_2d) == Float32
    end

    @testset "2D phantom - sagittal slice" begin
        # Test sagittal slice generation
        phantom_2d = create_tubes_phantom(64, 64, :sagittal)
        @test size(phantom_2d) == (64, 64)
        @test eltype(phantom_2d) == Float32
    end

    @testset "2D phantom - slice position" begin
        # Test with different slice positions
        phantom_at_0 = create_tubes_phantom(64, 64, :axial; slice_position = 0.0)
        phantom_at_2 = create_tubes_phantom(64, 64, :axial; slice_position = 2.0)

        @test size(phantom_at_0) == (64, 64)
        @test size(phantom_at_2) == (64, 64)
    end

    @testset "Small geometry configuration" begin
        # Test that phantom works even with very small geometry
        tg = TubesGeometry(outer_radius = 0.1, outer_height = 0.2, tube_wall_thickness = 0.005)
        ti = TubesIntensities(
            outer_cylinder = 0.25, tube_wall = 0.0,
            tube_fillings = collect(0.1:0.1:1.0)
        )  # 10 tubes

        phantom = create_tubes_phantom(64, 64, 64; geometry = tg, intensities = ti)
        @test size(phantom) == (64, 64, 64)
        @test maximum(phantom) > 0.0
    end

    @testset "Intensity variations" begin
        # Test that different intensities produce different results
        ti_low = TubesIntensities(outer_cylinder = 0.1, tube_wall = 0.0, tube_fillings = [0.2])
        ti_high = TubesIntensities(outer_cylinder = 0.9, tube_wall = 0.0, tube_fillings = [1.0])

        phantom_low = create_tubes_phantom(64, 64, 64; intensities = ti_low)
        phantom_high = create_tubes_phantom(64, 64, 64; intensities = ti_high)

        @test maximum(phantom_low) < maximum(phantom_high)
    end

    @testset "Custom gap fraction" begin
        # Test different gap fractions (with single tube to ensure feasibility)
        ti = TubesIntensities(tube_fillings = [0.5])

        tg_small = TubesGeometry(gap_fraction = 0.05)
        phantom_small = create_tubes_phantom(64, 64, 64; geometry = tg_small, intensities = ti)

        tg_large = TubesGeometry(gap_fraction = 0.25)
        phantom_large = create_tubes_phantom(64, 64, 64; geometry = tg_large, intensities = ti)

        @test size(phantom_small) == (64, 64, 64)
        @test size(phantom_large) == (64, 64, 64)
    end

    @testset "3D phantom multi-intensities" begin
        ti_list = [
            TubesIntensities(outer_cylinder = 0.2, tube_fillings = [0.1]),
            TubesIntensities(outer_cylinder = 0.7, tube_fillings = [0.3]),
            TubesIntensities(outer_cylinder = 0.9, tube_fillings = [0.8]),
        ]
        phantom_stack = create_tubes_phantom(32, 32, 32; intensities = ti_list)
        @test size(phantom_stack) == (32, 32, 32, length(ti_list))
        for (idx, ti) in enumerate(ti_list)
            single = create_tubes_phantom(32, 32, 32; intensities = ti)
            @test phantom_stack[:, :, :, idx] ≈ single
        end
    end

    @testset "Single tube" begin
        tg = TubesGeometry(outer_radius = 0.4, gap_fraction = 0.3, tube_wall_thickness = 0.06)
        ti = TubesIntensities(outer_cylinder = 0.25, tube_wall = 0.5, tube_fillings = [1.0])
        n = 200
        phantom = create_tubes_phantom(n, n, :axial; geometry = tg, intensities = ti)
        area(intensity) = count(==(Float32(intensity)), phantom) / n^2
        # The gap ends at 85 % of the outer radius, and the wall inside it is 0.06 thick.
        @test area(1.0) ≈ π * 0.28^2 rtol = 0.02
        @test area(0.5) ≈ π * (0.34^2 - 0.28^2) rtol = 0.02
        @test area(0.25) ≈ π * (0.4^2 - 0.34^2) rtol = 0.02
        @test phantom == reverse(phantom; dims = 1) == reverse(phantom; dims = 2)
        @test create_tubes_phantom(n, n, :axial; geometry = tg, intensities = TubesMask(tube_fillings = [true])) == (phantom .== 1)
    end

    @testset "Wall thickness" begin
        ti = TubesIntensities(outer_cylinder = 0.25, tube_wall = 0.5, tube_fillings = [1.0])
        n = 500 # voxels of 0.2 mm
        for thickness in (0.01, 0.03), gap_fraction in (0.1, 0.3)
            tg = TubesGeometry(; tube_wall_thickness = thickness, gap_fraction)
            slice = create_tubes_phantom(n, n, :coronal; geometry = tg, intensities = ti)
            # Both walls are on a line through the tube, along its axis and across it.
            @test count(==(0.5f0), slice[n ÷ 2, :]) ≈ 2 * thickness * n atol = 2
            @test count(==(0.5f0), slice[:, n ÷ 2]) ≈ 2 * thickness * n atol = 2
        end
        @test_throws "leaves no room" create_tubes_phantom(8, 8, 8; geometry = TubesGeometry(tube_wall_thickness = 0.12))
        @test_throws "leaves no room" create_tubes_phantom(8, 8, :axial; geometry = TubesGeometry(outer_height = 0.04))
        @test_throws "leaves no room" tubes_spins(8, 8, 8; geometry = TubesGeometry(outer_radius = 0.05))
    end

    @testset "2D phantom multi-intensities" begin
        ti_list = [
            TubesIntensities(outer_cylinder = 0.3, tube_fillings = [0.2]),
            TubesIntensities(outer_cylinder = 0.6, tube_fillings = [0.4]),
        ]
        phantom_stack = create_tubes_phantom(64, 64, :axial; intensities = ti_list)
        @test size(phantom_stack) == (64, 64, length(ti_list))
        for (idx, ti) in enumerate(ti_list)
            single = create_tubes_phantom(64, 64, :axial; intensities = ti)
            @test phantom_stack[:, :, idx] ≈ single
        end
    end

    @testset "Data type support - Float64" begin
        # Test generation with Float64 output
        phantom_f64 = create_tubes_phantom(32, 32, 32; eltype = Float64)
        @test eltype(phantom_f64) == Float64
        @test all(phantom_f64 .>= 0.0)
    end

    @testset "Data type support - Bool" begin
        ti = TubesIntensities(outer_cylinder = 0.2, tube_wall = 0.4, tube_fillings = [0.6, 0.8, 1.0])
        none = fill(false, 3)
        masks = [
            TubesMask(outer_cylinder = true, tube_fillings = none),
            TubesMask(tube_wall = true, tube_fillings = none),
            TubesMask(tube_fillings = [false, true, false]),
        ]
        for args in ((32, 32, 16), (48, 40, :axial), (48, 40, :coronal), (48, 40, :sagittal))
            phantom = create_tubes_phantom(args...; intensities = ti, eltype = Float64)
            for (mask, intensity) in zip(masks, (0.2, 0.4, 0.8))
                selected = create_tubes_phantom(args...; intensities = mask)
                @test eltype(selected) == Bool
                @test selected == (phantom .== intensity)
            end
            @test any(create_tubes_phantom(args...; intensities = masks[1]))
            stack = create_tubes_phantom(args...; intensities = masks)
            @test eltype(stack) == Bool
            @test stack == cat((create_tubes_phantom(args...; intensities = mask) for mask in masks)...; dims = ndims(stack))
        end

        phantom_f32 = create_tubes_phantom(32, 32, 32; eltype = Float32)
        phantom_f64 = create_tubes_phantom(32, 32, 32; eltype = Float64)

        @test eltype(phantom_f32) == Float32
        @test eltype(phantom_f64) == Float64
        # Values should be in same range
        @test maximum(phantom_f32) == Float32(maximum(phantom_f64))
    end

    @testset "Consistency - 2D from 3D" begin
        # Verify that 2D slices relate to 3D phantom
        tg = TubesGeometry(outer_radius = 0.4, outer_height = 0.8)
        ti = TubesIntensities(tube_fillings = [0.5])

        phantom_3d = create_tubes_phantom(64, 64, 64; geometry = tg, intensities = ti)
        phantom_2d = create_tubes_phantom(64, 64, :axial; geometry = tg, intensities = ti, slice_position = 0.0)

        @test size(phantom_2d) == (64, 64)

        # Middle z slice of 3D should be non-zero (cylinder extends through)
        mid_z = div(size(phantom_3d, 3), 2)
        @test any(phantom_3d[:, :, mid_z] .> 0.0)
    end

    @testset "Slices match the volume" begin
        n = 45
        tg = TubesGeometry(outer_height = 0.5)
        volume = create_tubes_phantom(n, n, n; geometry = tg)
        positions = ((1:n) .- (n + 1) / 2) .* (10 / n)
        for i in (15, 23, 29)
            slice(axis) = create_tubes_phantom(n, n, axis; geometry = tg, slice_position = positions[i])
            @test slice(:axial) == volume[:, :, i]
            @test slice(:coronal) == volume[:, i, :]
            @test slice(:sagittal) == volume[i, :, :]
        end
        # Voxels of 2, 2.5 and 3 mm
        volume = create_tubes_phantom(45, 41, 35; fov = (9, 10.25, 10.5), geometry = tg)
        @test volume[:, 21, :] == create_tubes_phantom(45, 35, :coronal; fov = (9, 10.5), geometry = tg)
        @test volume[23, :, :] == create_tubes_phantom(41, 35, :sagittal; fov = (10.25, 10.5), geometry = tg)
    end

    @testset "Parameter ranges" begin
        # Test with various parameter combinations
        phantom1 = create_tubes_phantom(32, 32, 32; fov = (5.0, 5.0, 5.0))
        @test size(phantom1) == (32, 32, 32)

        phantom2 = create_tubes_phantom(32, 32, 32; fov = (15.0, 15.0, 15.0))
        @test size(phantom2) == (32, 32, 32)

        phantom3 = create_tubes_phantom(32, 32, :axial; fov = (10.0, 10.0))
        @test size(phantom3) == (32, 32)
    end

    @testset "Invalid axis throws ArgumentError" begin
        @test_throws ArgumentError create_tubes_phantom(32, 32, :invalid)
    end

end
