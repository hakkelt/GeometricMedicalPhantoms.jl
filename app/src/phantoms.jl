# The `render_*` functions pass the phantom to `save` instead of returning it, because its type depends on
# the options. This way `save` is always called with a concrete type, which trimming requires.

struct PhantomRequest
    size::Vector{Int}
    fov::Vector{Float64}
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
    n = parse_size(options.size)
    fov = something(parse_fov(options.fov), fill(default_fov(options.type), length(n)))
    length(fov) == length(n) || fail("--fov dimensionality must match --size dimensionality")
    options.slice_position === nothing || length(n) == 2 ||
        fail("--slice-position applies to slices only, so --size must have 2 elements")
    plane = options.plane
    return PhantomRequest(
        n, fov, plane === nothing ? nothing : Symbol(plane),
        something(options.slice_position, 0.0), options.intensity, options.mask, options.geometry, options.stack,
        load_signal_vector(options.resp_signal), load_cardiac_volumes(options.cardiac_signal)
    )
end

# Default fields of view in cm, the same as those of the `create_*_phantom` functions
default_fov(type::String) = type == "shepp-logan" ? 20.0 : type == "torso" ? 30.0 : 10.0

is_slice(request::PhantomRequest) = length(request.size) == 2

slice_plane(request::PhantomRequest) = something(request.plane, :axial)

fov_tuple(request::PhantomRequest, ::Val{N}) where {N} = ntuple(i -> request.fov[i], Val(N))

# Voxel size in mm. The thickness of a slice is not defined, and 1 mm stands for it.
voxel_size(request::PhantomRequest) =
    ntuple(d -> d <= length(request.size) ? 10 * request.fov[d] / request.size[d] : 1.0, Val(3))

function render_shepp_logan(save::F, request::PhantomRequest) where {F}
    intensity = request.intensity
    mask = request.mask
    if mask !== nothing
        return render_shepp_logan(save, request, replace_fields(SheppLoganMask(), read_json_option(mask)))
    end
    preset = intensity === nothing ? "ct" : lowercase(strip(intensity))
    ti = if preset in ("ct", "default") || intensity === nothing
        CTSheppLoganIntensities()
    elseif preset == "mri"
        MRISheppLoganIntensities()
    else
        replace_fields(SheppLoganIntensities(), read_json_option(intensity))
    end
    return render_shepp_logan(save, request, ti)
end

function render_shepp_logan(save::F, request::PhantomRequest, ti::SheppLoganIntensities) where {F}
    n = request.size
    if is_slice(request)
        fov = fov_tuple(request, Val(2))
        save(create_shepp_logan_phantom(n[1], n[2], slice_plane(request); fov, request.slice_position, intensities = ti))
    else
        fov = fov_tuple(request, Val(3))
        save(create_shepp_logan_phantom(n[1], n[2], n[3]; fov, intensities = ti))
    end
    return nothing
end

function render_torso(save::F, request::PhantomRequest) where {F}
    intensity = request.intensity
    mask = request.mask
    if mask !== nothing
        split_signals(save, request, replace_fields(TorsoMask(), read_json_option(mask)))
    elseif intensity !== nothing
        split_signals(save, request, replace_fields(TorsoIntensities(), read_json_option(intensity)))
    else
        split_signals(save, request, TorsoIntensities())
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
        save::F, request::PhantomRequest, ti::TorsoIntensities,
        respiratory_signal::R, cardiac_volumes::C
    ) where {F, R <: Union{Nothing, Vector{Float64}}, C <: Union{Nothing, CardiacVolumes}}
    n = request.size
    if is_slice(request)
        fov = fov_tuple(request, Val(2))
        save(create_torso_phantom(n[1], n[2], slice_plane(request); fov, request.slice_position, respiratory_signal, cardiac_volumes, intensities = ti))
    else
        fov = fov_tuple(request, Val(3))
        save(create_torso_phantom(n[1], n[2], n[3]; fov, respiratory_signal, cardiac_volumes, intensities = ti))
    end
    return nothing
end

function render_tubes(save::F, request::PhantomRequest) where {F}
    intensity = request.intensity
    mask = request.mask
    geometry = request.geometry
    stack = request.stack
    tg = geometry === nothing ? TubesGeometry() : replace_fields(TubesGeometry(), read_json_option(geometry))
    if mask !== nothing
        render_tubes(save, request, tg, replace_fields(TubesMask(), read_json_option(mask)))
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
    if is_slice(request)
        fov = fov_tuple(request, Val(2))
        save(create_tubes_phantom(n[1], n[2], slice_plane(request); fov, request.slice_position, geometry = tg, intensities = ti))
    else
        fov = fov_tuple(request, Val(3))
        save(create_tubes_phantom(n[1], n[2], n[3]; fov, geometry = tg, intensities = ti))
    end
    return nothing
end
