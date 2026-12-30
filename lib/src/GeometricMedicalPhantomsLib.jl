module GeometricMedicalPhantomsLib

using GeometricMedicalPhantoms
using GeometricMedicalPhantoms: DEFAULT_TORSO_FOV_CM, draw_3D_torso_phantom!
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
const GmpTissueIntensities = TissueIntensities
const GmpTubesGeometry = TubesGeometry
const GmpSheppLoganIntensities = SheppLoganIntensities{Float64}
const GmpTissueMask = TissueMask
const GmpSheppLoganMask = SheppLoganIntensities{Bool}

for S in (GmpRespiratoryPhysiology, GmpCardiacPhysiology, GmpTissueIntensities, GmpTubesGeometry, GmpSheppLoganIntensities)
    all(==(Cdouble), fieldtypes(S)) || error("$S has fields that are not Float64")
end
for S in (GmpTissueMask, GmpSheppLoganMask)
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

load_or(ptr::Ptr{T}, default::T) where {T} = ptr == C_NULL ? default : unsafe_load(ptr)

load_or(ptr::Ptr{GmpTubesIntensities}, default::TubesIntensities{Float64}) = ptr == C_NULL ? default : load_tubes(ptr)

function load_tubes(ptr::Ptr{GmpTubesParameters{T}}) where {T}
    ti = unsafe_load(ptr)
    return TubesIntensities{T}(;
        ti.outer_cylinder, ti.tube_wall, tube_fillings = load_vector(ti.tube_fillings, Int(ti.n_tubes))
    )
end

load_mask(ptr::Ptr{T}) where {T} = unsafe_load(ptr)
load_mask(ptr::Ptr{GmpTubesMask}) = load_tubes(ptr)

load_vector(ptr::Ptr, n::Int) = [unsafe_load(ptr, i) for i in 1:n]

load_respiratory_signal(ptr::Ptr{Cdouble}, n::Int) = ptr == C_NULL ? nothing : load_vector(ptr, n)

function load_cardiac_volumes(chambers::NTuple{4, Ptr{Cdouble}}, n::Int)
    all(==(C_NULL), chambers) && return nothing
    any(==(C_NULL), chambers) && throw(ArgumentError("the volumes of all four chambers are required"))
    lv, rv, la, ra = map(ptr -> load_vector(ptr, n), chambers)
    return (; lv, rv, la, ra)
end

# ---------------------------------------------------------------------------
# Axis helper
# ---------------------------------------------------------------------------

function axis_from_cint(axis::Cint)
    axis == Cint(0) && return :axial
    axis == Cint(1) && return :coronal
    axis == Cint(2) && return :sagittal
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

Base.@ccallable function gmp_tissue_intensities_default(out::Ptr{GmpTissueIntensities})::Cvoid
    unsafe_store!(out, TissueIntensities())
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
    # Mirrors the range construction used by generate_respiratory_signal:
    #   t = 0 : (1/fs) : (duration - 1/fs)
    try
        return Cint(length(range(0.0; step = 1.0 / fs, stop = duration - 1.0 / fs)))
    catch
        return Cint(-1)
    end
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
    try
        phys = load_or(phys_ptr, RespiratoryPhysiology())
        t, sig = generate_respiratory_signal(Float64(duration), Float64(fs), Float64(rr); physiology = phys)
        len = min(length(t), Int(n))
        for i in 1:len
            unsafe_store!(t_out, t[i], i)
            unsafe_store!(sig_out, sig[i], i)
        end
        return Cint(0)
    catch
        return Cint(-1)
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
    try
        phys = load_or(phys_ptr, CardiacPhysiology())
        t, vols = generate_cardiac_signals(Float64(duration), Float64(fs), Float64(hr); physiology = phys)
        len = min(length(t), Int(n))
        for i in 1:len
            unsafe_store!(t_out, t[i], i)
            unsafe_store!(lv_out, vols.lv[i], i)
            unsafe_store!(rv_out, vols.rv[i], i)
            unsafe_store!(la_out, vols.la[i], i)
            unsafe_store!(ra_out, vols.ra[i], i)
        end
        return Cint(0)
    catch
        return Cint(-1)
    end
end

# ---------------------------------------------------------------------------
# Rendering helpers
# ---------------------------------------------------------------------------

# The phantom functions write intensities (`Cfloat`) or masks (`Bool`) into the buffer of the caller.
# Data layout: Fortran (column-major) order, time as last dimension.

# Runs `f` and returns an error code.
function guard(f::F)::Cint where {F}
    try
        f()
        return Cint(0)
    catch
        return Cint(-1)
    end
end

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

shepp_logan_3d(nx, ny, nz, ti, out) = guard() do
    store(out, create_shepp_logan_phantom(Int(nx), Int(ny), Int(nz); ti))
end

# axis: 0=axial, 1=coronal, 2=sagittal
function shepp_logan_2d(nx, ny, axis, slice_pos, ti, out)
    ax = axis_from_cint(axis)
    ax === nothing && return Cint(-2)
    return guard() do
        store(out, create_shepp_logan_phantom(Int(nx), Int(ny), ax; slice_position = slice_pos, ti))
    end
end

Base.@ccallable function gmp_create_shepp_logan_phantom_3d(
        nx::Cint,
        ny::Cint,
        nz::Cint,
        ti_ptr::Ptr{GmpSheppLoganIntensities},
        out::Ptr{Cfloat},
    )::Cint
    return shepp_logan_3d(nx, ny, nz, load_or(ti_ptr, CTSheppLoganIntensities()), out)
end

Base.@ccallable function gmp_create_shepp_logan_mask_3d(
        nx::Cint,
        ny::Cint,
        nz::Cint,
        mask_ptr::Ptr{GmpSheppLoganMask},
        out::Ptr{Bool},
    )::Cint
    mask_ptr == C_NULL && return Cint(-1)
    return shepp_logan_3d(nx, ny, nz, load_mask(mask_ptr), out)
end

Base.@ccallable function gmp_create_shepp_logan_phantom_2d(
        nx::Cint,
        ny::Cint,
        axis::Cint,
        slice_pos::Cdouble,
        ti_ptr::Ptr{GmpSheppLoganIntensities},
        out::Ptr{Cfloat},
    )::Cint
    return shepp_logan_2d(nx, ny, axis, slice_pos, load_or(ti_ptr, CTSheppLoganIntensities()), out)
end

Base.@ccallable function gmp_create_shepp_logan_mask_2d(
        nx::Cint,
        ny::Cint,
        axis::Cint,
        slice_pos::Cdouble,
        mask_ptr::Ptr{GmpSheppLoganMask},
        out::Ptr{Bool},
    )::Cint
    mask_ptr == C_NULL && return Cint(-1)
    return shepp_logan_2d(nx, ny, axis, slice_pos, load_mask(mask_ptr), out)
end

# ---------------------------------------------------------------------------
# Tubes phantom
# ---------------------------------------------------------------------------

tubes_3d(nx, ny, nz, tg, ti, out) = guard() do
    store(out, create_tubes_phantom(Int(nx), Int(ny), Int(nz); tg, ti))
end

function tubes_2d(nx, ny, axis, slice_pos, tg, ti, out)
    ax = axis_from_cint(axis)
    ax === nothing && return Cint(-2)
    return guard() do
        store(out, create_tubes_phantom(Int(nx), Int(ny), ax; slice_position = slice_pos, tg, ti))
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
    return tubes_3d(nx, ny, nz, load_or(tg_ptr, TubesGeometry()), load_or(ti_ptr, TubesIntensities()), out)
end

Base.@ccallable function gmp_create_tubes_mask_3d(
        nx::Cint,
        ny::Cint,
        nz::Cint,
        tg_ptr::Ptr{GmpTubesGeometry},
        mask_ptr::Ptr{GmpTubesMask},
        out::Ptr{Bool},
    )::Cint
    mask_ptr == C_NULL && return Cint(-1)
    return tubes_3d(nx, ny, nz, load_or(tg_ptr, TubesGeometry()), load_mask(mask_ptr), out)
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
    return tubes_2d(nx, ny, axis, slice_pos, load_or(tg_ptr, TubesGeometry()), load_or(ti_ptr, TubesIntensities()), out)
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
    mask_ptr == C_NULL && return Cint(-1)
    return tubes_2d(nx, ny, axis, slice_pos, load_or(tg_ptr, TubesGeometry()), load_mask(mask_ptr), out)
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

function torso_3d(nx, ny, nz, n_frames, resp, chambers, ti, out::Ptr{T}) where {T}
    min(nx, ny, nz) >= 1 || return Cint(-1)
    return guard() do
        with_signals(n_frames, resp, chambers) do nf, r, c
            # Renders into the buffer of the caller, because a copy would take as long as rendering.
            frames = unsafe_wrap(Array, out, (Int(nx), Int(ny), Int(nz), nf))
            image, bones = zeros(T, nx, ny, nz), fill(false, nx, ny, nz)
            draw_3D_torso_phantom!(frames, image, bones, DEFAULT_TORSO_FOV_CM, ti, r, c; max_threads = MAX_THREADS[])
            nothing
        end
    end
end

function torso_2d(nx, ny, axis, slice_pos, n_frames, resp, chambers, ti, out)
    ax = axis_from_cint(axis)
    ax === nothing && return Cint(-2)
    return guard() do
        with_signals(n_frames, resp, chambers) do nf, r, c
            phantom = create_torso_phantom(
                Int(nx), Int(ny), ax;
                slice_position = slice_pos, respiratory_signal = r, cardiac_volumes = c, ti, max_threads = MAX_THREADS[],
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
        ti_ptr::Ptr{GmpTissueIntensities},
        out::Ptr{Cfloat},
    )::Cint
    return torso_3d(nx, ny, nz, n_frames, resp, (cardiac_lv, cardiac_rv, cardiac_la, cardiac_ra), load_or(ti_ptr, TissueIntensities()), out)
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
        mask_ptr::Ptr{GmpTissueMask},
        out::Ptr{Bool},
    )::Cint
    mask_ptr == C_NULL && return Cint(-1)
    return torso_3d(nx, ny, nz, n_frames, resp, (cardiac_lv, cardiac_rv, cardiac_la, cardiac_ra), load_mask(mask_ptr), out)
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
        ti_ptr::Ptr{GmpTissueIntensities},
        out::Ptr{Cfloat},
    )::Cint
    return torso_2d(nx, ny, axis, slice_pos, n_frames, resp, (cardiac_lv, cardiac_rv, cardiac_la, cardiac_ra), load_or(ti_ptr, TissueIntensities()), out)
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
        mask_ptr::Ptr{GmpTissueMask},
        out::Ptr{Bool},
    )::Cint
    mask_ptr == C_NULL && return Cint(-1)
    return torso_2d(nx, ny, axis, slice_pos, n_frames, resp, (cardiac_lv, cardiac_rv, cardiac_la, cardiac_ra), load_mask(mask_ptr), out)
end

end # module GeometricMedicalPhantomsLib
