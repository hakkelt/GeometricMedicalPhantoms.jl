struct CLIError <: Exception
    message::String
end

Base.showerror(io::IO, e::CLIError) = print(io, e.message)

fail(message::String) = throw(CLIError(message))

# Suppresses the messages, for the precompilation workload.
const QUIET = Ref(false)

# `Base.stdout` has an abstract type, which trimming does not support.
say(message::String = "") = QUIET[] ? nothing : println(Core.stdout, message)

# Unlike `open(f, path, "w")`, this has no variable number of arguments, which trimming cannot resolve.
function write_file(f::F, path::String) where {F}
    io = open(path, "w")
    try
        f(io)
    finally
        close(io)
    end
    return nothing
end

# Writes all values with their own types. `write` with many arguments is not type-stable.
write_all(io::IO, xs::Vararg{Any, N}) where {N} = foreach(x -> write(io, x), xs)

pad_right(s::String, n::Int) = String(append!(collect(codeunits(s)), fill(UInt8(' '), max(0, n - ncodeunits(s)))))

function parse_dimensions(::Type{T}, value::String, name::String) where {T}
    dims = T[]
    for part in eachsplit(value, ',')
        isempty(strip(part)) && continue
        d = tryparse(T, strip(part))
        d === nothing && fail("$name must be a comma-separated list of numbers, got '$value'")
        d > 0 || fail("$name values must be positive")
        push!(dims, d)
    end
    2 <= length(dims) <= 3 || fail("$name must have 2 or 3 numbers")
    return dims
end

parse_size(value::String) = parse_dimensions(Int, value, "--size")
parse_fov(value::String) = parse_dimensions(Float64, value, "--fov")
parse_fov(::Nothing) = nothing

parse_plane(::Nothing) = nothing

function parse_plane(value::String)
    key = lowercase(strip(value))
    key == "axial" && return :axial
    key == "coronal" && return :coronal
    key == "sagittal" && return :sagittal
    return fail("Unsupported plane: $value")
end

function resolve_format(format::Union{Nothing, String}, out_path::String)
    if format !== nothing
        key = String(lowercase(strip(format)))
        haskey(FORMAT_ALIASES, key) || fail("Unsupported output format: $format")
        return FORMAT_ALIASES[key]
    end
    endswith(lowercase(out_path), ".nii.gz") && return "nifti"
    extension = String(lstrip(lowercase(splitext(out_path)[2]), '.'))
    # BART files are given without an extension, so the format cannot be inferred.
    if !haskey(FORMAT_ALIASES, extension) || FORMAT_ALIASES[extension] == "cfl"
        fail("Cannot infer format from --out. Please provide --format.")
    end
    return FORMAT_ALIASES[extension]
end

function resolve_signal_format(format::Union{Nothing, String}, out_path::String)
    if format !== nothing
        key = String(lowercase(strip(format)))
        key in ("csv", "json", "npy") || fail("Unsupported signal output format: $format")
        return key
    end
    extension = lowercase(splitext(out_path)[2])
    extension == ".json" && return "json"
    extension == ".npy" && return "npy"
    return "csv"
end
