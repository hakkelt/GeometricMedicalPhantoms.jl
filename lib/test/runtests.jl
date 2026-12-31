# Calls the C functions from Julia, without compiling the library. The smoke tests in this folder use the compiled
# library.
using GeometricMedicalPhantoms
using GeometricMedicalPhantomsLib
using Test

const Lib = GeometricMedicalPhantomsLib

# Converts an argument to the type that the C function declares. `nothing` stands for a null pointer.
c_argument(::Type{T}, x) where {T} = convert(T, x)
c_argument(::Type{P}, ::Nothing) where {P <: Ptr} = P(C_NULL)
c_argument(::Type{P}, x::Array) where {P <: Ptr} = pointer(x)::P
c_argument(::Type{P}, x::Ref) where {P <: Ptr} = Base.unsafe_convert(P, x)

function call(f, args...)
    types = fieldtypes(only(methods(f)).sig)[2:end]
    return GC.@preserve args f(map(c_argument, types, args)...)
end

last_error() = unsafe_string(Lib.gmp_last_error())

function default(f, ::Type{T}) where {T}
    out = Ref{T}()
    call(f, out)
    return out[]
end

# Array that a C function fills, after checking that it reports success
function filled(f, ::Type{T}, dims, args...) where {T}
    out = Array{T}(undef, dims)
    @test call(f, args..., out) == 0
    return out
end

const N = (14, 12, 10)
const SLICE = (14, 12)
const PLANES = ((0, :axial), (1, :coronal), (2, :sagittal))

@testset "C interface" begin
    @testset "defaults" begin
        @test unsafe_string(Lib.gmp_version()) == string(pkgversion(GeometricMedicalPhantoms))
        @test default(Lib.gmp_respiratory_physiology_default, RespiratoryPhysiology) === RespiratoryPhysiology()
        @test default(Lib.gmp_cardiac_physiology_default, CardiacPhysiology) === CardiacPhysiology()
        @test default(Lib.gmp_torso_intensities_default, Lib.GmpTorsoIntensities) === TorsoIntensities()
        @test default(Lib.gmp_tubes_geometry_default, TubesGeometry) === TubesGeometry()
        @test default(Lib.gmp_shepp_logan_ct_default, Lib.GmpSheppLoganIntensities) === CTSheppLoganIntensities()
        @test default(Lib.gmp_shepp_logan_mri_default, Lib.GmpSheppLoganIntensities) === MRISheppLoganIntensities()

        ti = TubesIntensities()
        fillings = zeros(length(ti.tube_fillings) + 2)
        out = Ref{Lib.GmpTubesIntensities}()
        call(Lib.gmp_tubes_intensities_default, out, fillings, length(fillings))
        @test (out[].outer_cylinder, out[].tube_wall) == (ti.outer_cylinder, ti.tube_wall)
        @test (out[].tube_fillings, out[].n_tubes) == (pointer(fillings), length(fillings))
        @test fillings == [ti.tube_fillings; ti.tube_fillings[1:2]]
    end

    @testset "number of threads" begin
        @test Lib.gmp_julia_get_pool_size() == Threads.nthreads()
        @test call(Lib.gmp_julia_set_max_threads, 0) == -1
        @test call(Lib.gmp_julia_set_max_threads, Threads.nthreads() + 1) == -1
        @test call(Lib.gmp_julia_set_max_threads, Threads.nthreads()) == 0
        @test Lib.gmp_julia_get_max_threads() == Threads.nthreads()
    end

    @testset "signals" begin
        duration, fs = 2.0, 12.0
        n = call(Lib.gmp_signal_length, duration, fs)
        for physiology in (nothing, RespiratoryPhysiology(min_volume = 2.2))
            t, signal = zeros(n), zeros(n)
            pointer_or_null = physiology === nothing ? nothing : Ref(physiology)
            @test call(Lib.gmp_generate_respiratory_signal, duration, fs, 14.0, pointer_or_null, t, signal, n) == 0
            expected = generate_respiratory_signal(
                duration, fs; respiratory_rate = 14.0, physiology = something(physiology, RespiratoryPhysiology())
            )
            @test (t, signal) == expected
        end
        t, lv, rv, la, ra = (zeros(n) for _ in 1:5)
        @test call(Lib.gmp_generate_cardiac_signals, duration, fs, 65.0, nothing, t, lv, rv, la, ra, n) == 0
        expected_t, volumes = generate_cardiac_signals(duration, fs; heart_rate = 65.0)
        @test t == expected_t
        @test (lv, rv, la, ra) == (volumes.lv, volumes.rv, volumes.la, volumes.ra)

        # The function writes only as many samples as the buffers can hold.
        short_t, short_signal = fill(-1.0, n), fill(-1.0, n)
        @test call(Lib.gmp_generate_respiratory_signal, duration, fs, 14.0, nothing, short_t, short_signal, 5) == 0
        @test short_t == [t[1:5]; fill(-1.0, n - 5)]
        @test all(==(-1), short_signal[6:end])
    end

    @testset "Shepp-Logan phantom" begin
        mask = SheppLoganMask(skull = true)
        mri = MRISheppLoganIntensities()
        @test filled(Lib.gmp_create_shepp_logan_phantom_3d, Cfloat, N, N..., nothing) ==
            create_shepp_logan_phantom(N...; intensities = CTSheppLoganIntensities())
        @test filled(Lib.gmp_create_shepp_logan_phantom_3d, Cfloat, N, N..., Ref(mri)) ==
            create_shepp_logan_phantom(N...; intensities = mri)
        @test filled(Lib.gmp_create_shepp_logan_mask_3d, Bool, N, N..., Ref(mask)) ==
            create_shepp_logan_phantom(N...; intensities = mask)
        for (axis, plane) in PLANES
            @test filled(Lib.gmp_create_shepp_logan_phantom_2d, Cfloat, SLICE, SLICE..., axis, 0.5, Ref(mri)) ==
                create_shepp_logan_phantom(SLICE..., plane; slice_position = 0.5, intensities = mri)
            @test filled(Lib.gmp_create_shepp_logan_mask_2d, Bool, SLICE, SLICE..., axis, 0.5, Ref(mask)) ==
                create_shepp_logan_phantom(SLICE..., plane; slice_position = 0.5, intensities = mask)
        end
    end

    @testset "tubes phantom" begin
        geometry = TubesGeometry(outer_radius = 0.35)
        intensities = TubesIntensities(outer_cylinder = 0.3, tube_wall = 0.1, tube_fillings = [0.2, 0.5, 0.9])
        mask = TubesMask(tube_fillings = [true, false, true])
        fillings, mask_fillings = intensities.tube_fillings, Vector{Bool}(mask.tube_fillings)
        GC.@preserve fillings mask_fillings begin
            ti = Ref(Lib.GmpTubesIntensities(intensities.outer_cylinder, intensities.tube_wall, pointer(fillings), 3))
            tm = Ref(Lib.GmpTubesMask(mask.outer_cylinder, mask.tube_wall, pointer(mask_fillings), 3))
            @test filled(Lib.gmp_create_tubes_phantom_3d, Cfloat, N, N..., nothing, nothing) == create_tubes_phantom(N...)
            @test filled(Lib.gmp_create_tubes_phantom_3d, Cfloat, N, N..., Ref(geometry), ti) ==
                create_tubes_phantom(N...; geometry, intensities)
            @test filled(Lib.gmp_create_tubes_mask_3d, Bool, N, N..., Ref(geometry), tm) ==
                create_tubes_phantom(N...; geometry, intensities = mask)
            for (axis, plane) in PLANES
                @test filled(Lib.gmp_create_tubes_phantom_2d, Cfloat, SLICE, SLICE..., axis, 0.05, Ref(geometry), ti) ==
                    create_tubes_phantom(SLICE..., plane; slice_position = 0.05, geometry, intensities)
                @test filled(Lib.gmp_create_tubes_mask_2d, Bool, SLICE, SLICE..., axis, 0.05, Ref(geometry), tm) ==
                    create_tubes_phantom(SLICE..., plane; slice_position = 0.05, geometry, intensities = mask)
            end
        end
    end

    @testset "torso phantom" begin
        intensities = TorsoIntensities(lung = 0.15)
        mask = TorsoMask(heart = true, lung = true)
        respiratory_signal = [2.4, 2.9, 3.4]
        volumes = (; lv = [130.0, 100.0, 60.0], rv = [140.0, 110.0, 70.0], la = [40.0, 50.0, 60.0], ra = [41.0, 51.0, 61.0])
        no_volumes = (nothing, nothing, nothing, nothing)
        for (frames, signal, chambers, motion) in (
                (0, nothing, no_volumes, (;)),
                (3, respiratory_signal, no_volumes, (; respiratory_signal)),
                (3, nothing, Tuple(volumes), (; cardiac_volumes = volumes)),
                (3, respiratory_signal, Tuple(volumes), (; respiratory_signal, cardiac_volumes = volumes)),
            )
            time = frames == 0 ? () : (frames,)
            args = (frames, signal, chambers...)
            @test filled(Lib.gmp_create_torso_phantom_3d, Cfloat, (N..., time...), N..., args..., Ref(intensities)) ==
                create_torso_phantom(N...; intensities, motion...)
            @test filled(Lib.gmp_create_torso_mask_3d, Bool, (N..., time...), N..., args..., Ref(mask)) ==
                create_torso_phantom(N...; intensities = mask, motion...)
            for (axis, plane) in PLANES
                slice_args = (SLICE..., axis, 1.5, args...)
                @test filled(Lib.gmp_create_torso_phantom_2d, Cfloat, (SLICE..., time...), slice_args..., nothing) ==
                    create_torso_phantom(SLICE..., plane; slice_position = 1.5, motion...)
                @test filled(Lib.gmp_create_torso_mask_2d, Bool, (SLICE..., time...), slice_args..., Ref(mask)) ==
                    create_torso_phantom(SLICE..., plane; slice_position = 1.5, intensities = mask, motion...)
            end
        end
    end

    @testset "errors" begin
        image, selected = zeros(Cfloat, N), zeros(Bool, N)
        no_signals = (nothing, nothing, nothing, nothing, nothing)
        function fails(code, message, f, args...)
            Lib.set_last_error("")
            return call(f, args...) == code && occursin(message, last_error())
        end

        axis_message = "axis must be 0 (axial), 1 (coronal) or 2 (sagittal)"
        @test fails(-2, axis_message, Lib.gmp_create_shepp_logan_phantom_2d, SLICE..., 3, 0.0, nothing, image)
        @test fails(-2, axis_message, Lib.gmp_create_tubes_phantom_2d, SLICE..., 3, 0.0, nothing, nothing, image)
        @test fails(-2, axis_message, Lib.gmp_create_torso_phantom_2d, SLICE..., 3, 0.0, 0, no_signals..., nothing, image)

        @test fails(-1, "positive integers", Lib.gmp_create_shepp_logan_phantom_3d, 0, 12, 10, nothing, image)
        @test fails(-1, "positive integers", Lib.gmp_create_torso_phantom_3d, 0, 12, 10, 0, no_signals..., nothing, image)
        @test fails(-1, "the mask is required", Lib.gmp_create_shepp_logan_mask_3d, N..., nothing, selected)
        @test fails(-1, "the mask is required", Lib.gmp_create_tubes_mask_3d, N..., nothing, nothing, selected)
        @test fails(-1, "the mask is required", Lib.gmp_create_torso_mask_3d, N..., 0, no_signals..., nothing, selected)
        no_fillings = Ref(Lib.GmpTubesIntensities(0.3, 0.1, C_NULL, 3))
        @test fails(-1, "tube_fillings is required", Lib.gmp_create_tubes_phantom_3d, N..., nothing, no_fillings, image)

        @test fails(-1, "several frames require a signal", Lib.gmp_create_torso_phantom_3d, N..., 3, no_signals..., nothing, image)
        one_chamber = (nothing, [130.0], nothing, nothing, nothing)
        @test fails(-1, "all four chambers", Lib.gmp_create_torso_phantom_3d, N..., 1, one_chamber..., nothing, image)

        @test fails(-1, "fs must be positive", Lib.gmp_signal_length, 10.0, 0.0)
        @test fails(-1, "too many samples", Lib.gmp_signal_length, 1.0e6, 1.0e6)
        # C code can store values in a struct that the constructor rejects.
        zero_geometry = Ref(reinterpret(TubesGeometry, ntuple(_ -> 0.0, fieldcount(TubesGeometry))))
        @test fails(-1, "outer_radius and outer_height must be positive", Lib.gmp_create_tubes_phantom_3d, N..., zero_geometry, nothing, image)

        @test Lib.guard(() -> throw(OutOfMemoryError())) == -1
        @test last_error() == "not enough memory"
        @test Lib.guard(() -> throw(KeyError(1))) == -1
        @test last_error() == "unexpected error in the library"
        # Longer messages than the buffer are cut.
        @test Lib.guard(() -> throw(ArgumentError("a"^600))) == -1
        @test last_error() == "a"^511
    end
end
