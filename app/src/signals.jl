const CardiacVolumes = @NamedTuple{lv::Vector{Float64}, rv::Vector{Float64}, la::Vector{Float64}, ra::Vector{Float64}}

# Returns the matrix of the values and the column names in lower case, which are empty without a header.
function read_numeric_csv(path::String)
    lines = String[strip(line) for line in eachsplit(read(path, String), '\n') if !isempty(strip(line))]
    isempty(lines) && fail("CSV file is empty: $path")

    first_tokens = String[strip(token) for token in eachsplit(lines[1], ',')]
    has_header = any(token -> tryparse(Float64, token) === nothing, first_tokens)
    header = has_header ? map(lowercase, first_tokens) : String[]
    rows = has_header ? lines[2:end] : lines
    isempty(rows) && fail("CSV file contains no numeric rows: $path")

    data = Matrix{Float64}(undef, length(rows), length(first_tokens))
    for (i, row) in enumerate(rows)
        tokens = String[strip(token) for token in eachsplit(row, ',')]
        length(tokens) == size(data, 2) || fail("Inconsistent CSV column count in $path")
        for (j, token) in enumerate(tokens)
            value = tryparse(Float64, token)
            value === nothing && fail("CSV entry '$token' in $path is not a number")
            data[i, j] = value
        end
    end
    return data, header
end

load_signal_vector(::Nothing) = nothing

function load_signal_vector(path::String)
    extension = lowercase(splitext(path)[2])
    if extension == ".json"
        json = parse_json(read(path, String))
        json.kind === :array && return json_vector(json, "signal")
        signal = json.kind === :object ? lookup(json, "signal") : nothing
        signal === nothing && fail("Respiratory JSON must be an array or include a 'signal' field")
        return json_vector(signal, "signal")
    elseif extension == ".csv"
        data, header = read_numeric_csv(path)
        column = findfirst(==("signal"), header)
        column === nothing || return data[:, column]
        time_column = findfirst(==("t"), header)
        time_column !== nothing && size(data, 2) == 2 && return data[:, 3 - time_column]
        return data[:, end]
    elseif extension == ".npy" || extension == ".npz"
        return read_npy_signal(path)
    end
    return fail("Unsupported respiratory signal format: $extension")
end

load_cardiac_volumes(::Nothing) = nothing

function load_cardiac_volumes(path::String)
    extension = lowercase(splitext(path)[2])
    if extension == ".json"
        json = parse_json(read(path, String))
        volume(name) = begin
            v = json.kind === :object ? lookup(json, name) : nothing
            v === nothing && fail("Cardiac JSON must be an object with lv, rv, la, ra fields")
            json_vector(v, name)
        end
        return CardiacVolumes((volume("lv"), volume("rv"), volume("la"), volume("ra")))
    elseif extension == ".csv"
        data, header = read_numeric_csv(path)
        n = size(data, 2)
        columns = map(name -> something(findfirst(==(name), header), 0), ("lv", "rv", "la", "ra"))
        if any(==(0), columns)
            n >= 4 || fail("Cardiac CSV must have 4 columns (lv, rv, la, ra) or 5 columns with leading time (t, lv, rv, la, ra)")
            columns = n == 4 ? (1, 2, 3, 4) : (2, 3, 4, 5)
        end
        return CardiacVolumes(map(column -> data[:, column], columns))
    end
    return fail("Unsupported cardiac signal format: $extension")
end

function parse_physiology(defaults, value::Union{Nothing, String})
    return value === nothing ? defaults : replace_fields(defaults, Float64, read_json_option(value))
end

function save_signal(path::String, format::String, names::Vector{String}, series::Vector{Vector{Float64}})
    if format == "npy"
        save_npz(path, names, series)
        return nothing
    end
    write_file(path) do io
        if format == "json"
            for (i, name) in enumerate(names)
                write_json(io, name, series[i], i == 1 ? '{' : ',')
            end
            print(io, '}')
        else
            println(io, join(names, ','))
            for row in eachindex(series[1])
                for (i, values) in enumerate(series)
                    i > 1 && print(io, ',')
                    print(io, values[row])
                end
                println(io)
            end
        end
    end
    return nothing
end
