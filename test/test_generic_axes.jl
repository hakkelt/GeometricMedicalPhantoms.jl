module TestGenericAxes

using GeometricMedicalPhantoms
using GeometricMedicalPhantoms: calculate_volume, count_voxels, idx_range
using KomaMRIBase
using OffsetArrays
using Test

shifted(x) = OffsetArray(x, ntuple(_ -> -2, ndims(x)))
viewed(x) = view(x, ntuple(_ -> Colon(), ndims(x))...)

same(a::T, b::T) where {T} = all(f -> isequal(getfield(a, f), getfield(b, f)), fieldnames(T))
same(a::SpinPhantom, b::SpinPhantom) =
    all(f -> getfield(a, f) == getfield(b, f), (:x, :y, :z, :tissue, :tissue_names)) &&
    length(a.motion) == length(b.motion) && all(splat(same), zip(a.motion, b.motion))

@testset "generic axes: $(nameof(wrap))" for wrap in (shifted, viewed)
    t = [0.0, 0.5, 1.0]
    signal = [2.4, 3.0, 2.7]
    volumes = (lv = [130.0, 60.0, 90.0], rv = [140.0, 70.0, 90.0], la = [30.0, 60.0, 40.0], ra = [30.0, 60.0, 40.0])
    fov, center = [20.0, 22.0, 24.0], [1.0, 2.0, 3.0]
    fillings = [0.1, 0.2, 0.3]

    # The frames and the tubes are counted from 1 in the result, whatever the indices of the input are.
    @testset "Phantoms $(length(args) == 3 && args[3] isa Int ? "3D" : "2D")" for args in ((12, 10, 8), (12, 10, :coronal))
        torso(; kwargs...) = create_torso_phantom(args...; kwargs...)
        tubes(intensities) = create_tubes_phantom(args...; intensities)
        @test torso(respiratory_signal = wrap(signal)) == torso(respiratory_signal = signal)
        @test torso(respiratory_signal = wrap(signal[1:1])) == torso(respiratory_signal = signal[1:1])
        @test torso(cardiac_volumes = map(wrap, volumes)) == torso(cardiac_volumes = volumes)
        intensities = [TubesIntensities(tube_fillings = fillings), TubesIntensities(tube_fillings = 2 .* fillings)]
        @test tubes(wrap(intensities)) == tubes(intensities)
        @test tubes(TubesIntensities(tube_fillings = wrap(fillings))) == tubes(intensities[1])
        fov_cm = fov[1:count(n -> n isa Int, args)]
        for create in (create_torso_phantom, create_shepp_logan_phantom, create_tubes_phantom)
            @test create(args...; fov = wrap(fov_cm)) == create(args...; fov = fov_cm)
        end
    end

    @testset "Spins" begin
        motion(f) = (respiratory_signal = f(signal), cardiac_volumes = map(f, volumes), time = f(t))
        @test same(
            torso_spins(12, 12, 12; fov = wrap(fov), center = wrap(center), motion(wrap)...),
            torso_spins(12, 12, 12; fov, center, motion(identity)...)
        )
        for spins in (shepp_logan_spins, tubes_spins)
            @test same(spins(9, 8, 7; fov = wrap(fov), center = wrap(center)), spins(9, 8, 7; fov, center))
        end
        water, gel = TissueProperties(ρ = 1.0, T1 = 3.0, T2 = 2.0), TissueProperties(ρ = 0.9, T1 = 0.8, T2 = 0.06)
        tissues(fillings) = TubesTissueProperties(outer_cylinder = water, tube_wall = gel, tube_fillings = fillings)
        @test tissues(wrap([gel, water])) == tissues([gel, water])
        spins = tubes_spins(12, 12, 8; n_tubes = 2)
        @test koma_phantom(spins, tissues(wrap([gel, water]))).T1 == koma_phantom(spins, tissues([gel, water])).T1
    end

    @testset "Validation" begin
        phantom = create_torso_phantom(12, 10, 8; respiratory_signal = signal)
        lungs = (0.07, 0.1)
        @test count_voxels(wrap(phantom), lungs) == count_voxels(phantom, lungs) > 0
        @test count_voxels(wrap(phantom), 0.08) == count_voxels(phantom, 0.08) > 0
        frame = phantom[:, :, :, 1]
        @test calculate_volume(wrap(frame), lungs, wrap(fov)) == calculate_volume(frame, lungs, fov) > 0
        @test calculate_volume(wrap(phantom), lungs, fov) == wrap(calculate_volume(phantom, lungs, fov))
    end

    @testset "Drawing" begin
        axs = (range(-1, 1, 9), range(-0.9, 1, 11), range(-1, 0.8, 10))
        drawn(image, args...) = (draw!(image, args...); image)
        for shape in (
                    Ellipsoid(0.1, -0.1, 0.05, 0.4, 0.6, 0.8, 1.0),
                    SuperEllipsoid(0.1, -0.1, 0.05, 0.4, 0.6, 0.8, (1.2, 2.5, 6.0), 1.0),
                    RotatedEllipsoid(0.1, -0.1, 0.05, 0.4, 0.6, 0.8, 0.3, 0.5, 0.7, 1.0),
                    CylinderX(0.1, -0.1, 0.05, 0.4, 1.1, 1.0),
                    CylinderY(0.1, -0.1, 0.05, 0.4, 1.1, 1.0),
                    CylinderZ(0.1, -0.1, 0.05, 0.4, 1.1, 1.0),
                ), convert_axis in (identity, collect)
            x, y, z = map(convert_axis, axs)
            volume = drawn(zeros(9, 11, 10), x, y, z, shape)
            @test any(!iszero, volume)
            @test drawn(wrap(zeros(9, 11, 10)), wrap(x), wrap(y), wrap(z), shape) == wrap(volume)
            image = drawn(zeros(9, 11), x, y, 0.0, shape)
            @test any(!iszero, image)
            @test drawn(wrap(zeros(9, 11)), wrap(x), wrap(y), 0.0, shape) == wrap(image)
        end
        ax = wrap(collect(axs[1]))
        @test ax[idx_range(ax, 0.0, 0.3)] == axs[1][idx_range(axs[1], 0.0, 0.3)]
    end
end

@testset "Region with the indices of the whole image" begin
    ax = range(-1, 1, 21)
    shape = Ellipsoid(0.1, -0.1, 0.0, 0.5, 0.6, 0.7, 1.0)
    whole = zeros(21, 21)
    draw!(whole, ax, ax, 0.0, shape)
    is, js = 8:15, 3:12
    region = OffsetArray(zeros(length(is), length(js)), is, js)
    draw!(region, OffsetArray(ax[is], is), OffsetArray(ax[js], js), 0.0, shape)
    @test all(I -> region[I] == whole[I], CartesianIndices(region))
end

@testset "Rejected offsets" begin
    ax, shape = range(-1, 1, 8), Ellipsoid(0, 0, 0, 1, 1, 1, 1.0)
    @test_throws "indices of the axes" draw!(shifted(zeros(8, 8)), ax, ax, 0.0, shape)
    @test_throws "indices of the axes" draw!(zeros(8, 8, 8), ax, shifted(ax), ax, shape)
    d, u = zeros(2, 3), [0.0, 1.0]
    @test_throws "offset arrays are not supported" SpinMotion(d, shifted(d), d, u, u)
    @test_throws "offset arrays are not supported" SpinPhantom(u, u, u, [1, 2], shifted([:a, :b]), SpinMotion{Float64}[])
end

end
