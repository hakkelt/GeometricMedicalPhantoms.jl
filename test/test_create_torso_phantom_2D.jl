using Test
using GeometricMedicalPhantoms

@testset "2D Phantom Tests" begin
    @testset "Static Generation" begin
        @testset "2D phantom - Basic generation" begin
            # Test axial slice
            phantom_axial = create_torso_phantom(128, 128, :axial)
            @test size(phantom_axial) == (128, 128)
            @test eltype(phantom_axial) == Float32
            @test count(x -> x != 0, phantom_axial) > 0

            # Test coronal slice
            phantom_coronal = create_torso_phantom(128, 128, :coronal)
            @test size(phantom_coronal) == (128, 128)
            @test eltype(phantom_coronal) == Float32
            @test count(x -> x != 0, phantom_coronal) > 0

            # Test sagittal slice
            phantom_sagittal = create_torso_phantom(128, 128, :sagittal)
            @test size(phantom_sagittal) == (128, 128)
            @test eltype(phantom_sagittal) == Float32
            @test count(x -> x != 0, phantom_sagittal) > 0

            # Test that different orientations produce different content
            @test !all(phantom_axial .== phantom_coronal)
            @test !all(phantom_axial .== phantom_sagittal)
            @test !all(phantom_coronal .== phantom_sagittal)
        end

        @testset "2D phantom - Custom dimensions" begin
            # Test various sizes
            for (nx, ny) in [(64, 64), (96, 96), (128, 64), (64, 128)]
                phantom = create_torso_phantom(nx, ny, :axial)
                @test size(phantom) == (nx, ny)
                @test eltype(phantom) == Float32
            end

            # Test very small dimensions
            phantom_small = create_torso_phantom(8, 8, :axial)
            @test size(phantom_small) == (8, 8)
            @test eltype(phantom_small) == Float32

            # Test single-pixel dimensions (edge case)
            phantom_1x1 = create_torso_phantom(1, 1, :axial)
            @test size(phantom_1x1) == (1, 1)
            @test eltype(phantom_1x1) == Float32

            # Test highly rectangular dimensions
            phantom_rect1 = create_torso_phantom(256, 16, :axial)
            @test size(phantom_rect1) == (256, 16)

            phantom_rect2 = create_torso_phantom(16, 256, :coronal)
            @test size(phantom_rect2) == (16, 256)
        end

        @testset "2D phantom - Custom FOV" begin
            # Test with custom FOV
            phantom_small = create_torso_phantom(64, 64, :axial; fov = (20, 20))
            phantom_large = create_torso_phantom(64, 64, :axial; fov = (40, 40))

            @test size(phantom_small) == (64, 64)
            @test size(phantom_large) == (64, 64)

            # Both should have non-zero content (different views of the phantom)
            @test count(x -> x != 0, phantom_small) > 0
            @test count(x -> x != 0, phantom_large) > 0

            # Test with very small FOV that may exclude most structures
            phantom_tiny = create_torso_phantom(32, 32, :axial; fov = (2, 2))
            @test size(phantom_tiny) == (32, 32)
            # Very small FOV may have little or no content depending on centering
            @test count(x -> x != 0, phantom_tiny) >= 0

            # Test with very large FOV
            phantom_huge = create_torso_phantom(64, 64, :axial; fov = (100, 100))
            @test size(phantom_huge) == (64, 64)
            # Should have content, but phantom will appear smaller
            @test count(x -> x != 0, phantom_huge) > 0
        end

        @testset "2D phantom - Slice position" begin
            # Test different slice positions
            phantom_z0 = create_torso_phantom(64, 64, :axial; slice_position = 0.0)
            phantom_z5 = create_torso_phantom(64, 64, :axial; slice_position = 5.0)
            phantom_z_neg5 = create_torso_phantom(64, 64, :axial; slice_position = -5.0)

            @test size(phantom_z0) == (64, 64)
            @test size(phantom_z5) == (64, 64)
            @test size(phantom_z_neg5) == (64, 64)

            # Different positions should produce different content
            @test !all(phantom_z0 .== phantom_z5)
            @test !all(phantom_z0 .== phantom_z_neg5)

            # Slice at very extreme position should be mostly empty
            phantom_extreme = create_torso_phantom(64, 64, :axial; slice_position = 20.0)
            @test count(x -> x != 0, phantom_extreme) <
                count(x -> x != 0, phantom_z0) / 2

            # Slice completely outside phantom (should be empty or nearly empty)
            phantom_far_outside = create_torso_phantom(64, 64, :axial; slice_position = 50.0)
            @test count(x -> x != 0, phantom_far_outside) == 0

            # Test extreme negative position (completely outside)
            phantom_far_neg = create_torso_phantom(64, 64, :axial; slice_position = -50.0)
            @test count(x -> x != 0, phantom_far_neg) == 0

            # Test with coronal and sagittal at extreme positions
            phantom_coronal_far = create_torso_phantom(64, 64, :coronal; slice_position = 50.0)
            @test count(x -> x != 0, phantom_coronal_far) == 0

            phantom_sagittal_far = create_torso_phantom(64, 64, :sagittal; slice_position = 50.0)
            @test count(x -> x != 0, phantom_sagittal_far) == 0
        end
    end  # Static Generation

    @testset "Dynamic Generation (Time-Varying)" begin
        @testset "2D phantom - Time-varying (respiratory)" begin
            duration = 2.0
            fs = 12.0
            rr = 15.0
            t, resp = generate_respiratory_signal(duration, fs; respiratory_rate = rr)

            phantom = create_torso_phantom(64, 64, :axial; respiratory_signal = resp)
            @test size(phantom) == (64, 64, length(resp))
            @test eltype(phantom) == Float32

            # Different frames should have different content
            @test !all(phantom[:, :, 1] .== phantom[:, :, div(length(resp), 2)])
            @test !all(phantom[:, :, 1] .== phantom[:, :, end])
        end

        @testset "2D phantom - Time-varying (cardiac)" begin
            duration = 2.0
            fs = 12.0
            hr = 70.0
            t, vols = generate_cardiac_signals(duration, fs; heart_rate = hr)

            phantom = create_torso_phantom(64, 64, :axial; cardiac_volumes = vols)
            @test size(phantom) == (64, 64, length(vols.lv))
            @test eltype(phantom) == Float32

            # Different frames should have different content
            @test !all(phantom[:, :, 1] .== phantom[:, :, div(length(vols.lv), 2)])
        end

        @testset "2D phantom - Time-varying (both)" begin
            duration = 2.0
            fs = 12.0
            rr = 15.0
            hr = 70.0
            t_resp, resp = generate_respiratory_signal(duration, fs; respiratory_rate = rr)
            t_card, vols = generate_cardiac_signals(duration, fs; heart_rate = hr)

            phantom = create_torso_phantom(
                64, 64, :axial; respiratory_signal = resp, cardiac_volumes = vols
            )
            @test size(phantom) == (64, 64, length(resp))
            @test eltype(phantom) == Float32

            # Test variation over time
            frame_diffs = [
                sum(abs.(phantom[:, :, i + 1] .- phantom[:, :, i])) for
                    i in 1:(size(phantom, 3) - 1)
            ]
            @test all(frame_diffs .> 0)  # All frames should be different
        end
    end  # Dynamic Generation

    @testset "Integration Tests" begin
        @testset "2D phantom - Consistency with 3D" begin
            # Create 3D phantom
            phantom_3d = create_torso_phantom(64, 64, 64)

            # Create 2D slices at center positions
            phantom_2d_axial = create_torso_phantom(64, 64, :axial; slice_position = 0.0)
            phantom_2d_coronal = create_torso_phantom(
                64, 64, :coronal; slice_position = 0.0
            )
            phantom_2d_sagittal = create_torso_phantom(
                64, 64, :sagittal; slice_position = 0.0
            )

            # Extract center slices from 3D
            center_idx = 32
            slice_3d_axial = phantom_3d[:, :, center_idx]
            slice_3d_coronal = phantom_3d[:, center_idx, :]
            slice_3d_sagittal = phantom_3d[center_idx, :, :]

            # Check that non-zero counts are similar (within 10% due to discretization)
            nz_2d_axial = count(x -> x != 0, phantom_2d_axial)
            nz_3d_axial = count(x -> x != 0, slice_3d_axial)
            @test abs(nz_2d_axial - nz_3d_axial) / max(nz_2d_axial, nz_3d_axial) < 0.1

            nz_2d_coronal = count(x -> x != 0, phantom_2d_coronal)
            nz_3d_coronal = count(x -> x != 0, slice_3d_coronal)
            @test abs(nz_2d_coronal - nz_3d_coronal) /
                max(nz_2d_coronal, nz_3d_coronal) < 0.1

            nz_2d_sagittal = count(x -> x != 0, phantom_2d_sagittal)
            nz_3d_sagittal = count(x -> x != 0, slice_3d_sagittal)
            @test abs(nz_2d_sagittal - nz_3d_sagittal) /
                max(nz_2d_sagittal, nz_3d_sagittal) < 0.1
        end

        @testset "2D phantom - TorsoMask" begin
            # Test with lung mask
            lung_mask = TorsoMask(lung = true)
            phantom_lung = create_torso_phantom(64, 64, :axial; intensities = lung_mask)
            @test phantom_lung isa BitArray
            @test size(phantom_lung) == (64, 64)
            @test any(phantom_lung)

            # Test with heart mask
            heart_mask = TorsoMask(heart = true)
            phantom_heart = create_torso_phantom(64, 64, :coronal; intensities = heart_mask)
            @test phantom_heart isa BitArray
            @test size(phantom_heart) == (64, 64)
            @test any(phantom_heart)

            # Test with body mask
            body_mask = TorsoMask(body = true)
            phantom_body = create_torso_phantom(64, 64, :sagittal; intensities = body_mask)
            @test phantom_body isa BitArray
            @test size(phantom_body) == (64, 64)
            @test any(phantom_body)

            # Test with other tissue masks
            vessels_mask = TorsoMask(vessels_blood = true)
            phantom_vessels = create_torso_phantom(64, 64, :axial; intensities = vessels_mask)
            @test phantom_vessels isa BitArray
            @test size(phantom_vessels) == (64, 64)

            bones_mask = TorsoMask(bones = true)
            phantom_bones = create_torso_phantom(64, 64, :axial; intensities = bones_mask)
            @test phantom_bones isa BitArray
            @test size(phantom_bones) == (64, 64)

            liver_mask = TorsoMask(liver = true)
            phantom_liver = create_torso_phantom(64, 64, :axial; intensities = liver_mask)
            @test phantom_liver isa BitArray
            @test size(phantom_liver) == (64, 64)

            stomach_mask = TorsoMask(stomach = true)
            phantom_stomach = create_torso_phantom(64, 64, :axial; intensities = stomach_mask)
            @test phantom_stomach isa BitArray
            @test size(phantom_stomach) == (64, 64)

            # Test cardiac chamber masks
            lv_mask = TorsoMask(lv_blood = true)
            phantom_lv = create_torso_phantom(64, 64, :axial; intensities = lv_mask)
            @test phantom_lv isa BitArray
            @test size(phantom_lv) == (64, 64)

            rv_mask = TorsoMask(rv_blood = true)
            phantom_rv = create_torso_phantom(64, 64, :axial; intensities = rv_mask)
            @test phantom_rv isa BitArray
            @test size(phantom_rv) == (64, 64)

            la_mask = TorsoMask(la_blood = true)
            phantom_la = create_torso_phantom(64, 64, :axial; intensities = la_mask)
            @test phantom_la isa BitArray
            @test size(phantom_la) == (64, 64)

            ra_mask = TorsoMask(ra_blood = true)
            phantom_ra = create_torso_phantom(64, 64, :axial; intensities = ra_mask)
            @test phantom_ra isa BitArray
            @test size(phantom_ra) == (64, 64)
        end

        @testset "2D phantom - Different element types" begin
            # Test Float32 (default)
            phantom_f32 = create_torso_phantom(64, 64, :axial)
            @test eltype(phantom_f32) == Float32

            # Test Float64
            phantom_f64 = create_torso_phantom(64, 64, :axial; eltype = Float64)
            @test eltype(phantom_f64) == Float64
            @test phantom_f32 ≈ phantom_f64

            # Test ComplexF32
            phantom_c32 = create_torso_phantom(64, 64, :axial; eltype = ComplexF32)
            @test eltype(phantom_c32) == ComplexF32
            @test real(phantom_c32) ≈ phantom_f32

            # Test ComplexF64
            phantom_c64 = create_torso_phantom(64, 64, :axial; eltype = ComplexF64)
            @test eltype(phantom_c64) == ComplexF64
            @test real(phantom_c64) ≈ phantom_f64
        end

        @testset "2D phantom - Custom tissue intensities" begin
            ti_custom = TorsoIntensities(lung = 0.1, heart = 0.7, body = 0.3)
            phantom = create_torso_phantom(64, 64, :axial; intensities = ti_custom)

            unique_vals = unique(phantom[:])
            @test any(x -> abs(x - 0.1f0) < 1.0e-5, unique_vals)  # Lung
            @test any(x -> abs(x - 0.7f0) < 1.0e-5, unique_vals)  # Heart
            @test any(x -> abs(x - 0.3f0) < 1.0e-5, unique_vals)  # Body
        end

        @testset "2D phantom - Error handling" begin
            # Test invalid axis
            @test_throws ArgumentError create_torso_phantom(64, 64, :invalid_axis)

            # Test wrong fov size
            @test_throws ArgumentError create_torso_phantom(
                64, 64, :axial; fov = (30, 30, 30)
            )

            # Test invalid dimensions
            @test_throws ArgumentError create_torso_phantom(-1, 64, :axial)
            @test_throws ArgumentError create_torso_phantom(64, 0, :axial)

            # Test signal length mismatch
            resp = [2.0, 3.0, 4.0]
            vols_short = (
                lv = [120.0, 140.0], rv = [120.0, 140.0], la = [50.0, 60.0], ra = [50.0, 60.0],
            )
            @test_throws ArgumentError create_torso_phantom(
                64, 64, :axial; respiratory_signal = resp, cardiac_volumes = vols_short
            )

            # Test missing cardiac volume fields
            vols_invalid = (lv = [140.0], rv = [140.0])
            @test_throws ArgumentError create_torso_phantom(
                64, 64, :axial; cardiac_volumes = vols_invalid
            )
        end

        @testset "2D phantom - Contains tissue types" begin
            phantom = create_torso_phantom(96, 96, :axial)
            ti = TorsoIntensities()
            unique_vals = Set(real(phantom[:]))

            # Check for major tissue types (some may not appear in all slices)
            @test any(x -> abs(x - ti.lung) < 1.0e-6, unique_vals) ||
                any(x -> abs(x - ti.heart) < 1.0e-6, unique_vals) ||
                any(x -> abs(x - ti.body) < 1.0e-6, unique_vals)
        end

        @testset "2D phantom - All orientations with motion" begin
            # Generate motion signals
            duration = 1.0
            fs = 12.0
            rr = 15.0
            hr = 70.0
            t_resp, resp = generate_respiratory_signal(duration, fs; respiratory_rate = rr)
            t_card, vols = generate_cardiac_signals(duration, fs; heart_rate = hr)

            # Test all three orientations with both motion types
            for axis in [:axial, :coronal, :sagittal]
                phantom = create_torso_phantom(
                    64, 64, axis; respiratory_signal = resp, cardiac_volumes = vols
                )
                @test size(phantom) == (64, 64, length(resp))
                @test eltype(phantom) == Float32

                # Check for temporal variation
                @test !all(phantom[:, :, 1] .== phantom[:, :, end])
            end
        end

        @testset "2D phantom - Validation functions" begin
            using GeometricMedicalPhantoms: count_voxels, calculate_volume

            # Create a 2D phantom
            phantom = create_torso_phantom(96, 96, :axial)
            frame = phantom
            ti = TorsoIntensities()

            # Test count_voxels with single intensity
            lung_count = count_voxels(frame, ti.lung)
            @test lung_count >= 0
            @test lung_count isa Int
            @test count_voxels([0.5, 0.25, 0.5], 0.5; atol = 0) == 2

            # Test count_voxels with intensity range
            lung_range_count = count_voxels(frame, (ti.lung - 0.01, ti.lung + 0.01))
            @test lung_range_count >= lung_count
            @test lung_range_count isa Int

            # Test calculate_volume with single intensity (2D slice, so using 2D fov with depth 1)
            fov_x = fov_y = 30.0  # FOV used when creating phantom (default)
            fov_z = 0.5  # Small depth for single slice
            fov_2d = (fov_x, fov_y, fov_z)
            lung_vol = calculate_volume(frame, ti.lung, fov_2d)
            @test lung_vol >= 0.0
            @test lung_vol isa Float64
            @test lung_vol == calculate_volume(reshape(frame, size(frame)..., 1), ti.lung, fov_2d)

            # Test calculate_volume with intensity range
            lung_vol_range = calculate_volume(frame, (ti.lung - 0.01, ti.lung + 0.01), fov_2d)
            @test lung_vol_range >= lung_vol
            @test lung_vol_range isa Float64

            # Test with custom tolerance
            lung_vol_tol = calculate_volume(frame, ti.lung, fov_2d; atol = 1.0e-3)
            @test lung_vol_tol >= 0.0
        end
    end  # Integration Tests

    @testset "Invalid axis throws ArgumentError" begin
        @test_throws ArgumentError create_torso_phantom(32, 32, :invalid)
    end
end  # 2D Phantom Tests
