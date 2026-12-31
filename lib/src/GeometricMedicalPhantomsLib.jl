module GeometricMedicalPhantomsLib

using GeometricMedicalPhantoms
using GeometricMedicalPhantoms: DEFAULT_TORSO_FOV_CM, check_grid, check_parameters, draw_3D_torso_phantom!, precompute_cardiac_scales,
    setup_and_validate_motion_signals, signal_times
using ThreadingUtilities: ThreadTask

# ---------------------------------------------------------------------------
# C-compatible struct definitions
#
# The parameter structs of the package contain only `Float64` fields, and those of the masks only `Bool` fields,
# so C code can pass them directly.
# Their field order must match the declarations in lib/include/geometric_medical_phantoms.h and in the
# Python bindings.
# ---------------------------------------------------------------------------

const GmpRespiratoryPhysiology = RespiratoryPhysiology
const GmpCardiacPhysiology = CardiacPhysiology
const GmpTorsoIntensities = TorsoIntensities{Float64}
const GmpTubesGeometry = TubesGeometry
const GmpSheppLoganIntensities = SheppLoganIntensities{Float64}
const GmpTorsoMask = TorsoIntensities{Bool}
const GmpSheppLoganMask = SheppLoganIntensities{Bool}

for S in (GmpRespiratoryPhysiology, GmpCardiacPhysiology, GmpTorsoIntensities, GmpTubesGeometry, GmpSheppLoganIntensities)
    all(==(Cdouble), fieldtypes(S)) || error("$S has fields that are not Float64")
end
for S in (GmpTorsoMask, GmpSheppLoganMask)
    all(==(Bool), fieldtypes(S)) || error("$S has fields that are not Bool")
end

# The intensities (`T = Cdouble`) and the mask (`T = Bool`) of the tubes phantom carry a pointer + length
# because tube_fillings is a variable-length array owned by the caller.
struct GmpTubesParameters{T}
    outer_cylinder::T
    tube_wall::T
    tube_fillings::Ptr{T}
    n_tubes::Cint
end

const GmpTubesIntensities = GmpTubesParameters{Cdouble}
const GmpTubesMask = GmpTubesParameters{Bool}

# ---------------------------------------------------------------------------
# Loading of arguments
# ---------------------------------------------------------------------------

load_struct(ptr::Ptr) = unsafe_load(ptr)

# `unsafe_load` does not call the constructor, which checks the values.
load_struct(ptr::Ptr{<:Union{GmpRespiratoryPhysiology, GmpCardiacPhysiology, GmpTubesGeometry}}) =
    check_parameters(unsafe_load(ptr))

function load_struct(ptr::Ptr{GmpTubesParameters{T}}) where {T}
    ti = unsafe_load(ptr)
    ti.tube_fillings == C_NULL && throw(ArgumentError("tube_fillings is required"))
    return TubesIntensities{T}(;
        ti.outer_cylinder, ti.tube_wall, tube_fillings = load_vector(ti.tube_fillings, Int(ti.n_tubes))
    )
end

load_or(ptr::Ptr, default) = ptr == C_NULL ? default : load_struct(ptr)

# Intensities have defaults, and masks are required.
load_parts(ptr::Ptr{GmpSheppLoganIntensities}) = load_or(ptr, CTSheppLoganIntensities())
load_parts(ptr::Ptr{GmpTubesIntensities}) = load_or(ptr, TubesIntensities())
load_parts(ptr::Ptr{GmpTorsoIntensities}) = load_or(ptr, TorsoIntensities())
function load_parts(ptr::Ptr{<:Union{GmpSheppLoganMask, GmpTubesMask, GmpTorsoMask}})
    ptr == C_NULL && throw(ArgumentError("the mask is required"))
    return load_struct(ptr)
end

load_vector(ptr::Ptr, n::Int) = [unsafe_load(ptr, i) for i in 1:n]

load_respiratory_signal(ptr::Ptr{Cdouble}, n::Int) = ptr == C_NULL ? nothing : load_vector(ptr, n)

function load_cardiac_volumes(chambers::NTuple{4, Ptr{Cdouble}}, n::Int)
    all(==(C_NULL), chambers) && return nothing
    any(==(C_NULL), chambers) && throw(ArgumentError("the volumes of all four chambers are required"))
    lv, rv, la, ra = map(ptr -> load_vector(ptr, n), chambers)
    return (; lv, rv, la, ra)
end

# ---------------------------------------------------------------------------
# Error codes
# ---------------------------------------------------------------------------

# Null-terminated message of the last error. The address of a global array does not change.
const LAST_ERROR = zeros(UInt8, 512)

function set_last_error(message::String)
    n = min(ncodeunits(message), length(LAST_ERROR) - 1)
    copyto!(LAST_ERROR, 1, codeunits(message), 1, n)
    LAST_ERROR[n + 1] = 0x00
    return nothing
end

# Trimming needs calls that can be resolved statically, so `showerror` cannot be used for all exceptions.
function set_last_error(error)
    message = error isa ArgumentError ? error.msg : nothing
    if message isa String
        set_last_error(message)
    elseif error isa OutOfMemoryError
        set_last_error("not enough memory")
    else
        set_last_error("unexpected error in the library")
    end
    return nothing
end

# Runs `f` and returns an error code.
function guard(f::F)::Cint where {F}
    try
        f()
        return Cint(0)
    catch error
        set_last_error(error)
        return Cint(-1)
    end
end

# ---------------------------------------------------------------------------
# Axis helper
# ---------------------------------------------------------------------------

function axis_from_cint(axis::Cint)
    axis == Cint(0) && return :axial
    axis == Cint(1) && return :coronal
    axis == Cint(2) && return :sagittal
    set_last_error("axis must be 0 (axial), 1 (coronal) or 2 (sagittal)")
    return nothing
end

# ---------------------------------------------------------------------------
# Utility
# ---------------------------------------------------------------------------

# Global constant so the pointer remains valid for the lifetime of the process.
# Version is read from the bundled package at compile time.
const _VERSION_CSTR = string(pkgversion(GeometricMedicalPhantoms))

# The first call of a function in this file starts Julia, and every function adopts the calling thread.

Base.@ccallable function gmp_version()::Ptr{Cchar}
    return pointer(_VERSION_CSTR)
end

Base.@ccallable function gmp_last_error()::Ptr{Cchar}
    return pointer(LAST_ERROR)
end

# threads.c defines `gmp_init` and the functions for the number of threads with these functions.
const MAX_THREADS = Threads.Atomic{Cint}(1)

Base.@ccallable function gmp_julia_set_max_threads(n::Cint)::Cint
    1 <= n <= Threads.nthreads() || return Cint(-1)
    MAX_THREADS[] = n
    return Cint(0)
end

Base.@ccallable function gmp_julia_get_max_threads()::Cint
    return MAX_THREADS[]
end

Base.@ccallable function gmp_julia_get_pool_size()::Cint
    return Threads.nthreads()
end

# Polyester starts its worker threads with this method through a `Task`, which trimming does not follow.
Base.Experimental.entrypoint(Tuple{ThreadTask})

# ---------------------------------------------------------------------------
# Default-filler functions
# Caller allocates the struct, we fill it with default values.
# ---------------------------------------------------------------------------

Base.@ccallable function gmp_respiratory_physiology_default(out::Ptr{GmpRespiratoryPhysiology})::Cvoid
    unsafe_store!(out, RespiratoryPhysiology())
    return nothing
end

Base.@ccallable function gmp_cardiac_physiology_default(out::Ptr{GmpCardiacPhysiology})::Cvoid
    unsafe_store!(out, CardiacPhysiology())
    return nothing
end

Base.@ccallable function gmp_torso_intensities_default(out::Ptr{GmpTorsoIntensities})::Cvoid
    unsafe_store!(out, TorsoIntensities())
    return nothing
end

Base.@ccallable function gmp_tubes_geometry_default(out::Ptr{GmpTubesGeometry})::Cvoid
    unsafe_store!(out, TubesGeometry())
    return nothing
end

# fillings_out: caller-allocated array of at least n_tubes doubles; filled
#               with the default filling intensities, repeated if n_tubes is larger
#               than their number.
# out:          receives the GmpTubesIntensities struct with tube_fillings
#               pointing to fillings_out.
Base.@ccallable function gmp_tubes_intensities_default(
        out::Ptr{GmpTubesIntensities},
        fillings_out::Ptr{Cdouble},
        n_tubes::Cint,
    )::Cvoid
    defaults = TubesIntensities()
    fillings = defaults.tube_fillings
    for i in 1:Int(n_tubes)
        unsafe_store!(fillings_out, fillings[mod1(i, length(fillings))], i)
    end
    unsafe_store!(out, GmpTubesIntensities(defaults.outer_cylinder, defaults.tube_wall, fillings_out, n_tubes))
    return nothing
end

Base.@ccallable function gmp_shepp_logan_ct_default(out::Ptr{GmpSheppLoganIntensities})::Cvoid
    unsafe_store!(out, CTSheppLoganIntensities())
    return nothing
end

Base.@ccallable function gmp_shepp_logan_mri_default(out::Ptr{GmpSheppLoganIntensities})::Cvoid
    unsafe_store!(out, MRISheppLoganIntensities())
    return nothing
end

# ---------------------------------------------------------------------------
# Signal length helper
# Returns the number of samples for a signal with the given duration and
# sampling frequency.  Use this to size the output buffers before calling
# gmp_generate_respiratory_signal / gmp_generate_cardiac_signals.
# ---------------------------------------------------------------------------

Base.@ccallable function gmp_signal_length(duration::Cdouble, fs::Cdouble)::Cint
    n = Ref(Cint(0))
    status = guard() do
        samples = length(signal_times(duration, fs))
        samples <= typemax(Cint) || throw(ArgumentError("the signal has too many samples"))
        n[] = samples
    end
    return status == 0 ? n[] : status
end

# ---------------------------------------------------------------------------
# Signal generation
# ---------------------------------------------------------------------------

Base.@ccallable function gmp_generate_respiratory_signal(
        duration::Cdouble,
        fs::Cdouble,
        rr::Cdouble,
        phys_ptr::Ptr{GmpRespiratoryPhysiology},
        t_out::Ptr{Cdouble},
        sig_out::Ptr{Cdouble},
        n::Cint,
    )::Cint
    return guard() do
        phys = load_or(phys_ptr, RespiratoryPhysiology())
        t, sig = generate_respiratory_signal(Float64(duration), Float64(fs); respiratory_rate = Float64(rr), physiology = phys)
        len = min(length(t), Int(n))
        for i in 1:len
            unsafe_store!(t_out, t[i], i)
            unsafe_store!(sig_out, sig[i], i)
        end
    end
end

Base.@ccallable function gmp_generate_cardiac_signals(
        duration::Cdouble,
        fs::Cdouble,
        hr::Cdouble,
        phys_ptr::Ptr{GmpCardiacPhysiology},
        t_out::Ptr{Cdouble},
        lv_out::Ptr{Cdouble},
        rv_out::Ptr{Cdouble},
        la_out::Ptr{Cdouble},
        ra_out::Ptr{Cdouble},
        n::Cint,
    )::Cint
    return guard() do
        phys = load_or(phys_ptr, CardiacPhysiology())
        t, vols = generate_cardiac_signals(Float64(duration), Float64(fs); heart_rate = Float64(hr), physiology = phys)
        len = min(length(t), Int(n))
        for i in 1:len
            unsafe_store!(t_out, t[i], i)
            unsafe_store!(lv_out, vols.lv[i], i)
            unsafe_store!(rv_out, vols.rv[i], i)
            unsafe_store!(la_out, vols.la[i], i)
            unsafe_store!(ra_out, vols.ra[i], i)
        end
    end
end

# ---------------------------------------------------------------------------
# Rendering helpers
# ---------------------------------------------------------------------------

# The phantom functions write intensities (`Cfloat`) or masks (`Bool`) into the buffer of the caller.
# Data layout: Fortran (column-major) order, time as last dimension.

function store(out::Ptr, phantom::AbstractArray)
    copyto!(unsafe_wrap(Array, out, size(phantom)), phantom)
    return nothing
end

# Call `f` with the concrete types of the optional signals. Trimming needs calls that can be resolved
# statically, and keyword arguments of type `Union{Nothing, ...}` prevent that.
@inline function split_signals(f::F, r, c) where {F}
    if r === nothing
        return c === nothing ? f(nothing, nothing) : f(nothing, c)
    end
    return c === nothing ? f(r, nothing) : f(r, c)
end

# ---------------------------------------------------------------------------
# Shepp-Logan phantom
# ---------------------------------------------------------------------------

shepp_logan_3d(nx, ny, nz, ti_ptr, out) = guard() do
    store(out, create_shepp_logan_phantom(Int(nx), Int(ny), Int(nz); intensities = load_parts(ti_ptr)))
end

# axis: 0=axial, 1=coronal, 2=sagittal
function shepp_logan_2d(nx, ny, axis, slice_pos, ti_ptr, out)
    ax = axis_from_cint(axis)
    ax === nothing && return Cint(-2)
    return guard() do
        store(out, create_shepp_logan_phantom(Int(nx), Int(ny), ax; slice_position = slice_pos, intensities = load_parts(ti_ptr)))
    end
end

Base.@ccallable function gmp_create_shepp_logan_phantom_3d(
        nx::Cint,
        ny::Cint,
        nz::Cint,
        ti_ptr::Ptr{GmpSheppLoganIntensities},
        out::Ptr{Cfloat},
    )::Cint
    return shepp_logan_3d(nx, ny, nz, ti_ptr, out)
end

Base.@ccallable function gmp_create_shepp_logan_mask_3d(
        nx::Cint,
        ny::Cint,
        nz::Cint,
        mask_ptr::Ptr{GmpSheppLoganMask},
        out::Ptr{Bool},
    )::Cint
    return shepp_logan_3d(nx, ny, nz, mask_ptr, out)
end

Base.@ccallable function gmp_create_shepp_logan_phantom_2d(
        nx::Cint,
        ny::Cint,
        axis::Cint,
        slice_pos::Cdouble,
        ti_ptr::Ptr{GmpSheppLoganIntensities},
        out::Ptr{Cfloat},
    )::Cint
    return shepp_logan_2d(nx, ny, axis, slice_pos, ti_ptr, out)
end

Base.@ccallable function gmp_create_shepp_logan_mask_2d(
        nx::Cint,
        ny::Cint,
        axis::Cint,
        slice_pos::Cdouble,
        mask_ptr::Ptr{GmpSheppLoganMask},
        out::Ptr{Bool},
    )::Cint
    return shepp_logan_2d(nx, ny, axis, slice_pos, mask_ptr, out)
end

# ---------------------------------------------------------------------------
# Tubes phantom
# ---------------------------------------------------------------------------

tubes_3d(nx, ny, nz, tg_ptr, ti_ptr, out) = guard() do
    tg = load_or(tg_ptr, TubesGeometry())
    store(out, create_tubes_phantom(Int(nx), Int(ny), Int(nz); geometry = tg, intensities = load_parts(ti_ptr)))
end

function tubes_2d(nx, ny, axis, slice_pos, tg_ptr, ti_ptr, out)
    ax = axis_from_cint(axis)
    ax === nothing && return Cint(-2)
    return guard() do
        tg = load_or(tg_ptr, TubesGeometry())
        store(out, create_tubes_phantom(Int(nx), Int(ny), ax; slice_position = slice_pos, geometry = tg, intensities = load_parts(ti_ptr)))
    end
end

Base.@ccallable function gmp_create_tubes_phantom_3d(
        nx::Cint,
        ny::Cint,
        nz::Cint,
        tg_ptr::Ptr{GmpTubesGeometry},
        ti_ptr::Ptr{GmpTubesIntensities},
        out::Ptr{Cfloat},
    )::Cint
    return tubes_3d(nx, ny, nz, tg_ptr, ti_ptr, out)
end

Base.@ccallable function gmp_create_tubes_mask_3d(
        nx::Cint,
        ny::Cint,
        nz::Cint,
        tg_ptr::Ptr{GmpTubesGeometry},
        mask_ptr::Ptr{GmpTubesMask},
        out::Ptr{Bool},
    )::Cint
    return tubes_3d(nx, ny, nz, tg_ptr, mask_ptr, out)
end

Base.@ccallable function gmp_create_tubes_phantom_2d(
        nx::Cint,
        ny::Cint,
        axis::Cint,
        slice_pos::Cdouble,
        tg_ptr::Ptr{GmpTubesGeometry},
        ti_ptr::Ptr{GmpTubesIntensities},
        out::Ptr{Cfloat},
    )::Cint
    return tubes_2d(nx, ny, axis, slice_pos, tg_ptr, ti_ptr, out)
end

Base.@ccallable function gmp_create_tubes_mask_2d(
        nx::Cint,
        ny::Cint,
        axis::Cint,
        slice_pos::Cdouble,
        tg_ptr::Ptr{GmpTubesGeometry},
        mask_ptr::Ptr{GmpTubesMask},
        out::Ptr{Bool},
    )::Cint
    return tubes_2d(nx, ny, axis, slice_pos, tg_ptr, mask_ptr, out)
end

# ---------------------------------------------------------------------------
# Torso phantom
# ---------------------------------------------------------------------------
#
# n_frames: number of time frames.
#   - 0 or 1 with NULL signal pointers: static phantom (1 frame output).
#   - >1 with valid signal pointers:    dynamic phantom (n_frames output).
# resp:           respiratory signal in liters, length n_frames (or NULL).
# cardiac_lv/rv/la/ra: cardiac chamber volumes in mL, length n_frames (or all NULL).
# out:            caller-allocated buffer; size = nx*ny*nz*max(n_frames,1) elements.

# Calls `f` with the number of frames, the respiratory signal and the cardiac volumes.
function with_signals(f::F, n_frames, resp, chambers) where {F}
    nf = max(Int(n_frames), 1)
    resp_signal = load_respiratory_signal(resp, nf)
    cardiac_volumes = load_cardiac_volumes(chambers, nf)
    nf > 1 && resp_signal === nothing && cardiac_volumes === nothing &&
        throw(ArgumentError("several frames require a signal"))
    split_signals((r, c) -> f(nf, r, c), resp_signal, cardiac_volumes)
    return nothing
end

function torso_3d(nx, ny, nz, n_frames, resp, chambers, ti_ptr, out::Ptr{T}) where {T}
    return guard() do
        check_grid((nx, ny, nz), DEFAULT_TORSO_FOV_CM)
        ti = load_parts(ti_ptr)
        with_signals(n_frames, resp, chambers) do nf, r, c
            # Renders into the buffer of the caller, because a copy would take as long as rendering.
            frames = unsafe_wrap(Array, out, (Int(nx), Int(ny), Int(nz), nf))
            image, bones = zeros(T, nx, ny, nz), fill(false, nx, ny, nz)
            signal, volumes, _ = setup_and_validate_motion_signals(r, c)
            scales = precompute_cardiac_scales(volumes, nf)
            draw_3D_torso_phantom!(frames, image, bones, DEFAULT_TORSO_FOV_CM, ti, signal, scales; max_threads = MAX_THREADS[])
            nothing
        end
    end
end

function torso_2d(nx, ny, axis, slice_pos, n_frames, resp, chambers, ti_ptr, out)
    ax = axis_from_cint(axis)
    ax === nothing && return Cint(-2)
    return guard() do
        ti = load_parts(ti_ptr)
        with_signals(n_frames, resp, chambers) do nf, r, c
            phantom = create_torso_phantom(
                Int(nx), Int(ny), ax;
                slice_position = slice_pos, respiratory_signal = r, cardiac_volumes = c, intensities = ti, max_threads = MAX_THREADS[],
            )
            store(out, phantom)
        end
    end
end

Base.@ccallable function gmp_create_torso_phantom_3d(
        nx::Cint,
        ny::Cint,
        nz::Cint,
        n_frames::Cint,
        resp::Ptr{Cdouble},
        cardiac_lv::Ptr{Cdouble},
        cardiac_rv::Ptr{Cdouble},
        cardiac_la::Ptr{Cdouble},
        cardiac_ra::Ptr{Cdouble},
        ti_ptr::Ptr{GmpTorsoIntensities},
        out::Ptr{Cfloat},
    )::Cint
    return torso_3d(nx, ny, nz, n_frames, resp, (cardiac_lv, cardiac_rv, cardiac_la, cardiac_ra), ti_ptr, out)
end

Base.@ccallable function gmp_create_torso_mask_3d(
        nx::Cint,
        ny::Cint,
        nz::Cint,
        n_frames::Cint,
        resp::Ptr{Cdouble},
        cardiac_lv::Ptr{Cdouble},
        cardiac_rv::Ptr{Cdouble},
        cardiac_la::Ptr{Cdouble},
        cardiac_ra::Ptr{Cdouble},
        mask_ptr::Ptr{GmpTorsoMask},
        out::Ptr{Bool},
    )::Cint
    return torso_3d(nx, ny, nz, n_frames, resp, (cardiac_lv, cardiac_rv, cardiac_la, cardiac_ra), mask_ptr, out)
end

Base.@ccallable function gmp_create_torso_phantom_2d(
        nx::Cint,
        ny::Cint,
        axis::Cint,
        slice_pos::Cdouble,
        n_frames::Cint,
        resp::Ptr{Cdouble},
        cardiac_lv::Ptr{Cdouble},
        cardiac_rv::Ptr{Cdouble},
        cardiac_la::Ptr{Cdouble},
        cardiac_ra::Ptr{Cdouble},
        ti_ptr::Ptr{GmpTorsoIntensities},
        out::Ptr{Cfloat},
    )::Cint
    return torso_2d(nx, ny, axis, slice_pos, n_frames, resp, (cardiac_lv, cardiac_rv, cardiac_la, cardiac_ra), ti_ptr, out)
end

Base.@ccallable function gmp_create_torso_mask_2d(
        nx::Cint,
        ny::Cint,
        axis::Cint,
        slice_pos::Cdouble,
        n_frames::Cint,
        resp::Ptr{Cdouble},
        cardiac_lv::Ptr{Cdouble},
        cardiac_rv::Ptr{Cdouble},
        cardiac_la::Ptr{Cdouble},
        cardiac_ra::Ptr{Cdouble},
        mask_ptr::Ptr{GmpTorsoMask},
        out::Ptr{Bool},
    )::Cint
    return torso_2d(nx, ny, axis, slice_pos, n_frames, resp, (cardiac_lv, cardiac_rv, cardiac_la, cardiac_ra), mask_ptr, out)
end

end # module GeometricMedicalPhantomsLib
