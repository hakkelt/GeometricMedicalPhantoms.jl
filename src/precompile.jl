using PrecompileTools: @compile_workload

@compile_workload begin
    # Physiological signal generation
    # Keep durations short (1.0 second) for fast precompilation
    generate_respiratory_signal(1.0, 10.0; respiratory_rate = 15.0)
    generate_cardiac_signals(1.0, 10.0; heart_rate = 70.0)

    # 2D phantom creation - Float32 (default)
    # Test different orientations with small dimensions
    create_torso_phantom(64, 64, :axial)
    create_torso_phantom(64, 64, :coronal)
    create_torso_phantom(64, 64, :sagittal)

    # 2D phantom creation - Float64
    create_torso_phantom(64, 64, :axial; eltype = Float64)

    # 2D phantom creation - ComplexF32
    create_torso_phantom(64, 64, :axial; eltype = ComplexF32)

    # 2D phantom creation - ComplexF64
    create_torso_phantom(64, 64, :axial; eltype = ComplexF64)

    # 2D phantom creation - TorsoMask
    create_torso_phantom(64, 64, :axial; intensities = TorsoMask(lung = true))
    create_torso_phantom(64, 64, :coronal; intensities = TorsoMask(lung = true))
    create_torso_phantom(64, 64, :sagittal; intensities = TorsoMask(lung = true))

    # 3D phantom creation - Float32 (default)
    # Keep dimensions small (64^3) for fast precompilation
    create_torso_phantom(64, 64, 64)

    # 3D phantom creation - Float64
    create_torso_phantom(64, 64, 64; eltype = Float64)

    # 3D phantom creation - ComplexF32
    create_torso_phantom(64, 64, 64; eltype = ComplexF32)

    # 3D phantom creation - ComplexF64
    create_torso_phantom(64, 64, 64; eltype = ComplexF64)

    # 3D phantom creation - TorsoMask
    create_torso_phantom(64, 64, 64; intensities = TorsoMask(lung = true))

    # Shepp-Logan phantom generation
    # 2D phantom creation - Float32 (default) with different orientations
    create_shepp_logan_phantom(64, 64, :axial)
    create_shepp_logan_phantom(64, 64, :coronal)
    create_shepp_logan_phantom(64, 64, :sagittal)

    # 2D phantom creation - Float32 with custom FOV
    create_shepp_logan_phantom(64, 64, :axial; fov = (20.0, 20.0))

    # 2D phantom creation - Float32 with MRI intensities
    create_shepp_logan_phantom(64, 64, :axial; intensities = MRISheppLoganIntensities())

    # 2D phantom creation - Float32 with CT intensities
    create_shepp_logan_phantom(64, 64, :axial; intensities = CTSheppLoganIntensities())

    # 2D phantom creation - Float32 with masking
    create_shepp_logan_phantom(64, 64, :axial; intensities = SheppLoganMask(skull = true))

    # 2D phantom creation - Float64
    create_shepp_logan_phantom(64, 64, :axial; eltype = Float64)

    # 2D phantom creation - ComplexF32
    create_shepp_logan_phantom(64, 64, :axial; eltype = ComplexF32)

    # 2D phantom creation - ComplexF64
    create_shepp_logan_phantom(64, 64, :axial; eltype = ComplexF64)

    # 3D phantom creation - Float32 (default)
    create_shepp_logan_phantom(64, 64, 64)

    # 3D phantom creation - Float32 with custom FOV
    create_shepp_logan_phantom(64, 64, 64; fov = (20.0, 20.0, 20.0))

    # 3D phantom creation - Float32 with MRI intensities
    create_shepp_logan_phantom(64, 64, 64; intensities = MRISheppLoganIntensities())

    # 3D phantom creation - Float32 with CT intensities
    create_shepp_logan_phantom(64, 64, 64; intensities = CTSheppLoganIntensities())

    # 3D phantom creation - Float32 with masking
    create_shepp_logan_phantom(64, 64, 64; intensities = SheppLoganMask(brain = true))

    # 3D phantom creation - Float64
    create_shepp_logan_phantom(64, 64, 64; eltype = Float64)

    # 3D phantom creation - ComplexF32
    create_shepp_logan_phantom(64, 64, 64; eltype = ComplexF32)

    # 3D phantom creation - ComplexF64
    create_shepp_logan_phantom(64, 64, 64; eltype = ComplexF64)

    # Tubes phantom generation
    # 2D phantom creation - Float32 (default) with different orientations
    create_tubes_phantom(64, 64, :axial)
    create_tubes_phantom(64, 64, :coronal)
    create_tubes_phantom(64, 64, :sagittal)

    # 2D phantom creation - Float32 with custom FOV
    create_tubes_phantom(64, 64, :axial; fov = (20.0, 20.0))

    # 2D phantom creation - Float64
    create_tubes_phantom(64, 64, :axial; eltype = Float64)

    # 2D phantom creation - ComplexF32
    create_tubes_phantom(64, 64, :axial; eltype = ComplexF32)

    # 2D phantom creation - ComplexF64
    create_tubes_phantom(64, 64, :axial; eltype = ComplexF64)

    # 3D phantom creation - Float32 (default)
    create_tubes_phantom(64, 64, 64)

    # 3D phantom creation - Float32 with custom FOV
    create_tubes_phantom(64, 64, 64; fov = (20.0, 20.0, 20.0))

    # 3D phantom creation - Float32 with custom geometry
    create_tubes_phantom(64, 64, 64; geometry = TubesGeometry())

    # 3D phantom creation - Float32 with custom intensities
    create_tubes_phantom(64, 64, 64; intensities = TubesIntensities())

    # 3D phantom creation - Float64
    create_tubes_phantom(64, 64, 64; eltype = Float64)

    # 3D phantom creation - ComplexF32
    create_tubes_phantom(64, 64, 64; eltype = ComplexF32)

    # 3D phantom creation - ComplexF64
    create_tubes_phantom(64, 64, 64; eltype = ComplexF64)
end
