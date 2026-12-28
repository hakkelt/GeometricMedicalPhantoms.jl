function main(args::Vector{String})
    try
        if isempty(args)
            print_usage()
            return 1
        end

        command = args[1]
        rest = args[2:end]

        if command == "phantom"
            return run_phantom(rest)
        elseif command == "signals"
            return run_signals(rest)
        elseif command == "info"
            return run_info()
        elseif is_help(command)
            print_usage()
            return 0
        else
            say("Unknown command: $command")
            print_usage()
            return 1
        end
    catch e
        say(string("Error: ", error_message(e)))
        return 1
    end
end

is_help(arg::String) = arg == "-h" || arg == "--help"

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

function print_usage()
    say("Usage:")
    say("  geomphantoms phantom <type> --size <nx,ny[,nz]> --out <path> [options]")
    say("  geomphantoms signals <type> --out <path> [options]")
    say("  geomphantoms info")
    say()
    say("Phantoms: shepp-logan, torso, tubes")
    say("Signals: respiratory, cardiac")
    say()
    say("Run 'geomphantoms phantom --help' or 'geomphantoms signals --help' for the options.")
    return nothing
end

function run_info()
    say("GeometricMedicalPhantoms CLI")
    say(string("Package version: ", PACKAGE_VERSION))
    say(string("Julia version: ", JULIA_VERSION))
    return 0
end

function run_phantom(args::Vector{String})
    if any(is_help, args)
        print_options("phantom", join(PHANTOM_TYPES, "|"), PHANTOM_OPTIONS)
        return 0
    end
    type, options = parse_options(args, PHANTOM_OPTIONS)
    type in PHANTOM_TYPES || fail("Unsupported phantom type: $type")
    option(name) = get(options, name, nothing)

    out_path = required_option(options, "--out")
    request = PhantomRequest(
        parse_size(required_option(options, "--size")), parse_fov(option("--fov")),
        parse_plane(option("--plane")), float_option(options, "--slice-position", 0.0),
        option("--intensity"), option("--mask"), option("--geometry"), option("--stack"),
        load_signal_vector(option("--resp-signal")), load_cardiac_volumes(option("--cardiac-signal"))
    )
    fov = request.fov
    fov === nothing || length(fov) == length(request.size) ||
        fail("--fov dimensionality must match --size dimensionality")
    format = resolve_format(option("--format"), out_path)

    save(data) = save_output(out_path, format, data; request.plane)
    if type == "shepp-logan"
        render_shepp_logan(save, request)
    elseif type == "torso"
        render_torso(save, request)
    else
        render_tubes(save, request)
    end
    say("Saved phantom to $out_path")

    if !haskey(options, "--no-meta")
        meta_path = get(options, "--meta", out_path * ".json")
        write_metadata(meta_path, type, request, format, out_path)
        say("Saved metadata to $meta_path")
    end
    return 0
end

two_digits(x::Integer) = string(x < 10 ? "0" : "", x)

# Local time in ISO 8601 format
function timestamp()
    t = Libc.TmStruct(time())
    date = string(t.year + 1900, "-", two_digits(t.month + 1), "-", two_digits(t.mday))
    return string(date, "T", two_digits(t.hour), ":", two_digits(t.min), ":", two_digits(t.sec))
end

function write_metadata(path::String, type::String, request::PhantomRequest, format::String, out_path::String)
    plane = request.plane
    write_file(path) do io
        write_json(io, "command", "phantom", '{')
        write_json(io, "type", type, ',')
        write_json(io, "size", request.size, ',')
        write_json(io, "fov", request.fov, ',')
        write_json(io, "plane", plane === nothing ? nothing : String(plane), ',')
        write_json(io, "slice_position", request.slice_position, ',')
        write_json(io, "format", format, ',')
        write_json(io, "output", out_path, ',')
        write_json(io, "timestamp", timestamp(), ',')
        write_json(io, "package_version", PACKAGE_VERSION, ',')
        write_json(io, "julia_version", JULIA_VERSION, ',')
        print(io, '}')
    end
    return nothing
end

function run_signals(args::Vector{String})
    if any(is_help, args)
        print_options("signals", join(SIGNAL_TYPES, "|"), SIGNAL_OPTIONS)
        return 0
    end
    type, options = parse_options(args, SIGNAL_OPTIONS)
    type in SIGNAL_TYPES || fail("Unsupported signal type: $type")

    out_path = required_option(options, "--out")
    format = resolve_signal_format(get(options, "--format", nothing), out_path)
    duration = float_option(options, "--duration", 10.0)
    fs = float_option(options, "--fs", 24.0)
    rate = float_option(options, "--rate", type == "cardiac" ? 70.0 : 15.0)
    physiology_json = get(options, "--physiology", nothing)

    if type == "respiratory"
        physiology = parse_physiology(RespiratoryPhysiology(), physiology_json)
        t, signal = generate_respiratory_signal(duration, fs, rate; physiology)
        save_signal(out_path, format, ["t", "signal"], [collect(t), signal])
    else
        physiology = parse_physiology(CardiacPhysiology(), physiology_json)
        t, volumes = generate_cardiac_signals(duration, fs, rate; physiology)
        save_signal(out_path, format, ["t", "lv", "rv", "la", "ra"], [t, volumes.lv, volumes.rv, volumes.la, volumes.ra])
    end

    say("Saved signal to $out_path")
    return 0
end
