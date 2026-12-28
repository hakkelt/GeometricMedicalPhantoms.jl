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

slice_plane(request::PhantomRequest) = something(request.plane, :axial)

function fov_tuple(request::PhantomRequest, default::Float64, ::Val{N}) where {N}
    fov = request.fov
    return ntuple(i -> fov === nothing ? default : fov[i], Val(N))
end

function render_shepp_logan(save::F, request::PhantomRequest) where {F}
    intensity = request.intensity
    mask = request.mask
    if mask !== nothing
        return render_shepp_logan(save, request, replace_fields(SheppLoganMask(), Bool, read_json_option(mask)))
    end
    preset = intensity === nothing ? "ct" : lowercase(strip(intensity))
    ti = if preset == "ct"
        CTSheppLoganIntensities()
    elseif preset == "mri"
        MRISheppLoganIntensities()
    elseif preset == "default" || intensity === nothing
        SheppLoganIntensities()
    else
        replace_fields(SheppLoganIntensities(), Float64, read_json_option(intensity))
    end
    return render_shepp_logan(save, request, ti)
end

function render_shepp_logan(save::F, request::PhantomRequest, ti::SheppLoganIntensities) where {F}
    n = request.size
    if length(n) == 2
        fov = fov_tuple(request, 20.0, Val(2))
        save(create_shepp_logan_phantom(n[1], n[2], slice_plane(request); fov, request.slice_position, ti))
    else
        fov = fov_tuple(request, 20.0, Val(3))
        save(create_shepp_logan_phantom(n[1], n[2], n[3]; fov, ti))
    end
    return nothing
end

function render_torso(save::F, request::PhantomRequest) where {F}
    intensity = request.intensity
    mask = request.mask
    if mask !== nothing
        split_signals(save, request, replace_fields(TissueMask(), Bool, read_json_option(mask)))
    elseif intensity !== nothing
        split_signals(save, request, replace_fields(TissueIntensities(), Float64, read_json_option(intensity)))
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
        fov = fov_tuple(request, 30.0, Val(2))
        save(create_torso_phantom(n[1], n[2], slice_plane(request); fov, request.slice_position, respiratory_signal, cardiac_volumes, ti))
    else
        fov = fov_tuple(request, 30.0, Val(3))
        save(create_torso_phantom(n[1], n[2], n[3]; fov, respiratory_signal, cardiac_volumes, ti))
    end
    return nothing
end

function parse_tubes_intensities(json::JSONValue)
    defaults = TubesIntensities()
    check_keys(json, ["outer_cylinder", "tube_wall", "tube_fillings"])
    outer = lookup(json, "outer_cylinder")
    wall = lookup(json, "tube_wall")
    fillings = lookup(json, "tube_fillings")
    return TubesIntensities{Float64}(
        outer === nothing ? defaults.outer_cylinder : json_number(Float64, outer, "outer_cylinder"),
        wall === nothing ? defaults.tube_wall : json_number(Float64, wall, "tube_wall"),
        fillings === nothing ? defaults.tube_fillings : json_vector(fillings, "tube_fillings"),
    )
end

function render_tubes(save::F, request::PhantomRequest) where {F}
    intensity = request.intensity
    geometry = request.geometry
    stack = request.stack
    tg = geometry === nothing ? TubesGeometry() : replace_fields(TubesGeometry(), Float64, read_json_option(geometry))
    if stack !== nothing
        json = read_json_option(stack)
        json.kind === :array && !isempty(json.items) || fail("--stack must be a JSON array of intensity objects")
        render_tubes(save, request, tg, [parse_tubes_intensities(item) for item in json.items])
    elseif intensity !== nothing
        render_tubes(save, request, tg, parse_tubes_intensities(read_json_option(intensity)))
    else
        render_tubes(save, request, tg, TubesIntensities())
    end
    return nothing
end

function render_tubes(
        save::F, request::PhantomRequest, tg::TubesGeometry,
        ti::Union{TubesIntensities{Float64}, Vector{TubesIntensities{Float64}}}
    ) where {F}
    n = request.size
    if length(n) == 2
        fov = fov_tuple(request, 10.0, Val(2))
        save(create_tubes_phantom(n[1], n[2], slice_plane(request); fov, request.slice_position, tg, ti))
    else
        fov = fov_tuple(request, 10.0, Val(3))
        save(create_tubes_phantom(n[1], n[2], n[3]; fov, tg, ti))
    end
    return nothing
end
