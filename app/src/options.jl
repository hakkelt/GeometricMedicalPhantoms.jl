struct Option
    name::String        # with the leading dashes
    placeholder::String # empty for flags
    help::String
end

const PHANTOM_OPTIONS = [
    Option("--size", "SIZE", "Number of voxels, e.g. 256,256 or 256,256,128 (required)"),
    Option("--out", "PATH", "Output path (required)"),
    Option("--fov", "FOV", "Field of view in cm, e.g. 30,30 or 30,30,30"),
    Option("--plane", "PLANE", "Slice plane of 2D output and frame orientation of TIFF stacks: axial, coronal, sagittal"),
    Option("--slice-position", "CM", "Slice position in cm for 2D output (default: 0.0)"),
    Option("--format", "FORMAT", "Output format: $(join(SUPPORTED_OUTPUT_FORMATS, ", "))"),
    Option("--meta", "PATH", "Path of the JSON metadata (default: <out>.json)"),
    Option("--no-meta", "", "Do not write JSON metadata"),
    Option("--intensity", "JSON", "Intensity preset (ct, mri, default) or JSON (text or file path)"),
    Option("--mask", "JSON", "Mask as JSON (text or file path)"),
    Option("--geometry", "JSON", "Geometry as JSON (text or file path)"),
    Option("--stack", "JSON", "JSON array of intensity objects (text or file path)"),
    Option("--resp-signal", "PATH", "Respiratory signal (CSV, JSON or NPY file)"),
    Option("--cardiac-signal", "PATH", "Cardiac volumes (CSV or JSON file)"),
]

const SIGNAL_OPTIONS = [
    Option("--out", "PATH", "Output path (required)"),
    Option("--duration", "SECONDS", "Duration in seconds (default: 10.0)"),
    Option("--fs", "HZ", "Sampling rate in Hz (default: 24.0)"),
    Option("--rate", "RATE", "Breaths or heartbeats per minute (default: 15.0 or 70.0)"),
    Option("--physiology", "JSON", "Physiology as JSON (text or file path)"),
    Option("--format", "FORMAT", "Output format: csv, json, npy"),
]

function print_options(command::String, types::String, options::Vector{Option})
    say("Usage: geomphantoms $command <$types> [options]")
    say()
    for option in options
        say(string("  ", pad_right(string(option.name, " ", option.placeholder), 25), option.help))
    end
    say(string("  ", pad_right("-h, --help", 25), "Show this help"))
    return nothing
end

# Options can be shortened as long as the prefix is unique.
function find_option(options::Vector{Option}, name::String)
    matches = Option[]
    for option in options
        option.name == name && return option
        startswith(option.name, name) && push!(matches, option)
    end
    isempty(matches) && fail("Unknown option: $name")
    length(matches) == 1 || fail("Ambiguous option: $name")
    return matches[1]
end

# Returns the type argument and the option values. The value of a flag is an empty string.
function parse_options(args::Vector{String}, options::Vector{Option})
    values = Dict{String, String}()
    positional = String[]
    i = 1
    while i <= length(args)
        arg = args[i]
        i += 1
        if !startswith(arg, "--")
            push!(positional, arg)
            continue
        end
        separator = findfirst('=', arg)
        name = separator === nothing ? arg : arg[1:prevind(arg, separator)]
        option = find_option(options, name)
        if isempty(option.placeholder)
            separator === nothing || fail("Option $(option.name) does not take a value")
            values[option.name] = ""
        elseif separator !== nothing
            values[option.name] = arg[nextind(arg, separator):end]
        else
            i <= length(args) && !startswith(args[i], "--") || fail("Option $(option.name) requires a value")
            values[option.name] = args[i]
            i += 1
        end
    end
    length(positional) == 1 || fail("Expected one type argument, got $(length(positional))")
    return positional[1], values
end

function required_option(values::Dict{String, String}, name::String)
    haskey(values, name) || fail("Required option $name was not provided")
    return values[name]
end

function float_option(values::Dict{String, String}, name::String, default::Float64)
    haskey(values, name) || return default
    value = tryparse(Float64, values[name])
    value === nothing && fail("Option $name must be a number, got '$(values[name])'")
    return value
end
