function main(args::Vector{String})
    try
        options = runparse(COMMANDS, args; progname = "geomphantoms", help_flags = ["--help", "-h"])
        options isa OptParse.Status && return Int(options)
        run_command(options)
        return 0
    catch e
        println(Core.stderr, "Error: ", error_message(e))
        return 1
    end
end

function error_message(@nospecialize(e))
    if e isa CLIError
        return e.message
    elseif e isa SystemError
        return string(e.prefix, ": ", Libc.strerror(e.errnum))
    elseif e isa TaskFailedException
        return error_message(e.task.result)
    elseif e isa Union{ArgumentError, ErrorException, Base.IOError}
        message = e.msg
        message isa String && return message
    end
    return string("unexpected ", nameof(typeof(e)))
end

function run_command(::Val{:info})
    say("GeometricMedicalPhantoms CLI")
    say(string("Package version: ", PACKAGE_VERSION))
    say(string("Julia version: ", JULIA_VERSION))
    return nothing
end

function check_supported(options::PhantomOptions)
    type = options.type
    check(option::String, value, supported::Bool) =
        value === nothing || supported || fail("$option does not apply to the $type phantom")
    (options.intensity !== nothing) + (options.mask !== nothing) + (options.stack !== nothing) <= 1 ||
        fail("--intensity, --mask and --stack cannot be combined")
    check("--geometry", options.geometry, type == "tubes")
    check("--stack", options.stack, type == "tubes")
    check("--resp-signal", options.resp_signal, type == "torso")
    check("--cardiac-signal", options.cardiac_signal, type == "torso")
    return nothing
end

function run_command(options::PhantomOptions)
    check_supported(options)
    request = PhantomRequest(options)
    out_path = options.out
    format = resolve_format(options.format, out_path)
    format != "gif" || length(request.size) == 2 || fail("GIF output requires a slice, so --size must have 2 elements")

    # The plane orders the slices of a volume. The third dimension of a slice with motion is the time.
    plane = length(request.size) == 3 ? request.plane : nothing
    save(data) = save_output(out_path, format, data; plane, voxel_size = voxel_size(request), is_slice = is_slice(request))
    if options.type == "shepp-logan"
        render_shepp_logan(save, request)
    elseif options.type == "torso"
        render_torso(save, request)
    else
        render_tubes(save, request)
    end
    say("Saved phantom to $out_path")

    if !options.no_meta
        meta_path = something(options.meta, out_path * ".json")
        write_metadata(meta_path, options, request, format)
        say("Saved metadata to $meta_path")
    end
    return nothing
end

two_digits(x::Integer) = string(x < 10 ? "0" : "", x)

# Local time in ISO 8601 format. `Libc.strftime` does not support trimming.
function timestamp()
    t = Libc.TmStruct(time())
    date = string(t.year + 1900, "-", two_digits(t.month + 1), "-", two_digits(t.mday))
    return string(date, "T", two_digits(t.hour), ":", two_digits(t.min), ":", two_digits(t.sec))
end

struct Metadata
    command::String
    type::String
    size::Vector{Int}
    fov::Vector{Float64}
    plane::Union{Nothing, String}
    slice_position::Union{Nothing, Float64}
    intensity::Union{Nothing, String}
    mask::Union{Nothing, String}
    geometry::Union{Nothing, String}
    stack::Union{Nothing, String}
    resp_signal::Union{Nothing, String}
    cardiac_signal::Union{Nothing, String}
    format::String
    output::String
    timestamp::String
    package_version::String
    julia_version::String
end

function write_metadata(path::String, options::PhantomOptions, request::PhantomRequest, format::String)
    plane = is_slice(request) ? slice_plane(request) : request.plane
    metadata = Metadata(
        "phantom", options.type, request.size, request.fov, plane === nothing ? nothing : String(plane),
        is_slice(request) ? request.slice_position : nothing, options.intensity, options.mask, options.geometry, options.stack,
        options.resp_signal, options.cardiac_signal, format, options.out, timestamp(), PACKAGE_VERSION, JULIA_VERSION
    )
    write_file(io -> print(io, JSON.json(metadata)), path)
    return nothing
end

function run_command(options::SignalOptions)
    out_path = options.out
    format = resolve_signal_format(options.format, out_path)
    if options.type == "respiratory"
        physiology = parse_physiology(RespiratoryPhysiology(), options.physiology)
        rate = something(options.rate, 15.0)
        t, signal = generate_respiratory_signal(options.duration, options.fs; respiratory_rate = rate, physiology)
        save_signal(out_path, format, (; t = collect(t), signal))
    else
        physiology = parse_physiology(CardiacPhysiology(), options.physiology)
        rate = something(options.rate, 70.0)
        t, volumes = generate_cardiac_signals(options.duration, options.fs; heart_rate = rate, physiology)
        save_signal(out_path, format, (; t, volumes.lv, volumes.rv, volumes.la, volumes.ra))
    end
    say("Saved signal to $out_path")
    return nothing
end
