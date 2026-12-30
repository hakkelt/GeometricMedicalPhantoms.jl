# The `render_*` functions pass the phantom to `save` instead of returning it, because its type depends on
# the options. This way `save` is always called with a concrete type, which trimming requires.

struct PhantomRequest
    size::Vector{Int}
    fov::Union{Nothing, Vector{Float64}}
    plane::Union{Nothing, Symbol}
    slice_position::Float64
    intensity::Union{Nothing, String}
    mask::Union{Nothing, String}
    geometry::Union{Nothing, String}
    stack::Union{Nothing, String}
    respiratory_signal::Union{Nothing, Vector{Float64}}
    cardiac_volumes::Union{Nothing, CardiacVolumes}
end

function PhantomRequest(options::PhantomOptions)
    plane = options.plane
    return PhantomRequest(
        parse_size(options.size), parse_fov(options.fov), plane === nothing ? nothing : Symbol(plane),
        options.slice_position, options.intensity, options.mask, options.geometry, options.stack,
        load_signal_vector(options.resp_signal), load_cardiac_volumes(options.cardiac_signal)
    )
end

# Default fields of view in cm, the same as those of the `create_*_phantom` functions
const SHEPP_LOGAN_FOV = 20.0
const TORSO_FOV = 30.0
const TUBES_FOV = 10.0

slice_plane(request::PhantomRequest) = something(request.plane, :axial)

function fov_tuple(request::PhantomRequest, default::Float64, ::Val{N}) where {N}
    fov = request.fov
    return ntuple(i -> fov === nothing ? default : fov[i], Val(N))
end

function render_shepp_logan(save::F, request::PhantomRequest) where {F}
    intensity = request.intensity
    mask = request.mask
    if mask !== nothing
        return render_shepp_logan(save, request, replace_fields(SheppLoganMask(), read_json_option(mask)))
    end
    preset = intensity === nothing ? "ct" : lowercase(strip(intensity))
    ti = if preset == "ct"
        CTSheppLoganIntensities()
    elseif preset == "mri"
        MRISheppLoganIntensities()
    elseif preset == "default" || intensity === nothing
        SheppLoganIntensities()
    else
        replace_fields(SheppLoganIntensities(), read_json_option(intensity))
    end
    return render_shepp_logan(save, request, ti)
end

function render_shepp_logan(save::F, request::PhantomRequest, ti::SheppLoganIntensities) where {F}
    n = request.size
    if length(n) == 2
        fov = fov_tuple(request, SHEPP_LOGAN_FOV, Val(2))
        save(create_shepp_logan_phantom(n[1], n[2], slice_plane(request); fov, request.slice_position, ti))
    else
        fov = fov_tuple(request, SHEPP_LOGAN_FOV, Val(3))
        save(create_shepp_logan_phantom(n[1], n[2], n[3]; fov, ti))
    end
    return nothing
end

function render_torso(save::F, request::PhantomRequest) where {F}
    intensity = request.intensity
    mask = request.mask
    if mask !== nothing
        split_signals(save, request, replace_fields(TissueMask(), read_json_option(mask)))
    elseif intensity !== nothing
        split_signals(save, request, replace_fields(TissueIntensities(), read_json_option(intensity)))
    else
        split_signals(save, request, TissueIntensities())
    end
    return nothing
end

# Calls `render_torso` with the concrete types of the optional signals.
function split_signals(save::F, request::PhantomRequest, ti::T) where {F, T}
    respiratory = request.respiratory_signal
    cardiac = request.cardiac_volumes
    if respiratory === nothing
        cardiac === nothing ? render_torso(save, request, ti, nothing, nothing) : render_torso(save, request, ti, nothing, cardiac)
    else
        cardiac === nothing ? render_torso(save, request, ti, respiratory, nothing) : render_torso(save, request, ti, respiratory, cardiac)
    end
    return nothing
end

function render_torso(
        save::F, request::PhantomRequest, ti::Union{TissueIntensities, TissueMask},
        respiratory_signal::R, cardiac_volumes::C
    ) where {F, R <: Union{Nothing, Vector{Float64}}, C <: Union{Nothing, CardiacVolumes}}
    n = request.size
    if length(n) == 2
        fov = fov_tuple(request, TORSO_FOV, Val(2))
        save(create_torso_phantom(n[1], n[2], slice_plane(request); fov, request.slice_position, respiratory_signal, cardiac_volumes, ti))
    else
        fov = fov_tuple(request, TORSO_FOV, Val(3))
        save(create_torso_phantom(n[1], n[2], n[3]; fov, respiratory_signal, cardiac_volumes, ti))
    end
    return nothing
end

# `TubesMask()` selects all parts, but the option selects only the given ones, as for the other phantoms.
const EMPTY_TUBES_MASK = TubesMask(outer_cylinder = false, tube_wall = false, tube_fillings = fill(false, 6))

function render_tubes(save::F, request::PhantomRequest) where {F}
    intensity = request.intensity
    mask = request.mask
    geometry = request.geometry
    stack = request.stack
    tg = geometry === nothing ? TubesGeometry() : replace_fields(TubesGeometry(), read_json_option(geometry))
    if mask !== nothing
        render_tubes(save, request, tg, replace_fields(EMPTY_TUBES_MASK, read_json_option(mask)))
    elseif stack !== nothing
        json = read_json_option(stack)
        items = is_json_type(json, JSON.JSONTypes.ARRAY) ? json_items(json) : JSONValue[]
        isempty(items) && fail("--stack must be a JSON array of intensity objects")
        render_tubes(save, request, tg, [replace_fields(TubesIntensities(), item) for item in items])
    elseif intensity !== nothing
        render_tubes(save, request, tg, replace_fields(TubesIntensities(), read_json_option(intensity)))
    else
        render_tubes(save, request, tg, TubesIntensities())
    end
    return nothing
end

function render_tubes(
        save::F, request::PhantomRequest, tg::TubesGeometry,
        ti::Union{TubesIntensities{Float64}, TubesIntensities{Bool}, Vector{TubesIntensities{Float64}}}
    ) where {F}
    n = request.size
    if length(n) == 2
        fov = fov_tuple(request, TUBES_FOV, Val(2))
        save(create_tubes_phantom(n[1], n[2], slice_plane(request); fov, request.slice_position, tg, ti))
    else
        fov = fov_tuple(request, TUBES_FOV, Val(3))
        save(create_tubes_phantom(n[1], n[2], n[3]; fov, tg, ti))
    end
    return nothing
end
