# JSON reader with a single concrete value type, so that every access has an inferred type.
struct JSONValue
    kind::Symbol                # :null, :bool, :number, :string, :array or :object
    number::Float64             # value of numbers; 1.0 or 0.0 for booleans
    text::String                # value of strings
    keys::Vector{String}        # keys of objects
    items::Vector{JSONValue}    # elements of arrays, values of objects
end

JSONValue(kind::Symbol; number = 0.0, text = "", keys = String[], items = JSONValue[]) =
    JSONValue(kind, number, text, keys, items)

mutable struct JSONReader
    const data::Vector{UInt8}
    position::Int
end

json_error(r::JSONReader, what::String) = fail("Invalid JSON: $what at byte $(r.position)")

function parse_json(text::String)
    r = JSONReader(collect(codeunits(text)), 1)
    value = read_value(r)
    peek_token(r) == 0x00 || json_error(r, "unexpected data after the value")
    return value
end

# Next byte that is not white space, or 0x00 at the end
function peek_token(r::JSONReader)
    while r.position <= length(r.data)
        c = r.data[r.position]
        c in (UInt8(' '), UInt8('\t'), UInt8('\n'), UInt8('\r')) || return c
        r.position += 1
    end
    return 0x00
end

function expect(r::JSONReader, c::Char)
    peek_token(r) == UInt8(c) || json_error(r, "expected '$c'")
    r.position += 1
    return nothing
end

function read_value(r::JSONReader)
    c = peek_token(r)
    if c == UInt8('{')
        return read_object(r)
    elseif c == UInt8('[')
        return read_array(r)
    elseif c == UInt8('"')
        return JSONValue(:string; text = read_string(r))
    elseif c == UInt8('t')
        read_word(r, "true")
        return JSONValue(:bool; number = 1.0)
    elseif c == UInt8('f')
        read_word(r, "false")
        return JSONValue(:bool)
    elseif c == UInt8('n')
        read_word(r, "null")
        return JSONValue(:null)
    end
    return read_number(r)
end

function read_object(r::JSONReader)
    keys = String[]
    items = JSONValue[]
    expect(r, '{')
    if peek_token(r) != UInt8('}')
        while true
            peek_token(r) == UInt8('"') || json_error(r, "expected a key")
            push!(keys, read_string(r))
            expect(r, ':')
            push!(items, read_value(r))
            peek_token(r) == UInt8(',') || break
            r.position += 1
        end
    end
    expect(r, '}')
    return JSONValue(:object; keys, items)
end

function read_array(r::JSONReader)
    items = JSONValue[]
    expect(r, '[')
    if peek_token(r) != UInt8(']')
        while true
            push!(items, read_value(r))
            peek_token(r) == UInt8(',') || break
            r.position += 1
        end
    end
    expect(r, ']')
    return JSONValue(:array; items)
end

function read_word(r::JSONReader, word::String)
    last = r.position + ncodeunits(word) - 1
    if last > length(r.data) || view(r.data, r.position:last) != codeunits(word)
        json_error(r, "unexpected character")
    end
    r.position = last + 1
    return nothing
end

function read_number(r::JSONReader)
    first = r.position
    while r.position <= length(r.data) && (r.data[r.position] in UInt8('0'):UInt8('9') || r.data[r.position] in codeunits("+-.eE"))
        r.position += 1
    end
    value = tryparse(Float64, String(r.data[first:(r.position - 1)]))
    value === nothing && json_error(r, "expected a value")
    return JSONValue(:number; number = value)
end

function read_string(r::JSONReader)
    expect(r, '"')
    out = UInt8[]
    while true
        r.position <= length(r.data) || json_error(r, "unterminated string")
        c = r.data[r.position]
        r.position += 1
        if c == UInt8('"')
            return String(out)
        elseif c == UInt8('\\')
            r.position <= length(r.data) || json_error(r, "unterminated string")
            e = r.data[r.position]
            r.position += 1
            if e == UInt8('u')
                append!(out, codeunits(string(read_escaped_char(r))))
            elseif e in codeunits("\"\\/")
                push!(out, e)
            else
                k = findfirst(==(e), codeunits("bfnrt"))
                k === nothing && json_error(r, "invalid escape sequence")
                push!(out, codeunits("\b\f\n\r\t")[k])
            end
        else
            push!(out, c)
        end
    end
    return
end

function read_hex4(r::JSONReader)
    r.position + 3 <= length(r.data) || json_error(r, "incomplete \\u escape sequence")
    code = tryparse(UInt32, String(r.data[r.position:(r.position + 3)]); base = 16)
    code === nothing && json_error(r, "invalid \\u escape sequence")
    r.position += 4
    return code
end

function read_escaped_char(r::JSONReader)
    code = read_hex4(r)
    if 0xd800 <= code < 0xdc00 # first half of a surrogate pair
        read_word(r, "\\u")
        code = 0x00010000 + ((code - 0xd800) << 10) + (read_hex4(r) - 0xdc00)
    end
    return isvalid(Char, code) ? Char(code) : json_error(r, "invalid \\u escape sequence")
end

# Option values can be JSON text or the path of a JSON file.
function read_json_option(value::String)
    is_json = startswith(lstrip(value), '{') || startswith(lstrip(value), '[')
    return parse_json(is_json || !isfile(value) ? value : read(value, String))
end

function lookup(object::JSONValue, key::String)
    k = findlast(==(key), object.keys)
    return k === nothing ? nothing : object.items[k]
end

json_number(::Type{Float64}, v::JSONValue, name::String) =
    v.kind === :number ? v.number : fail("'$name' must be a number")

function json_number(::Type{Bool}, v::JSONValue, name::String)
    is_bool = v.kind === :bool || (v.kind === :number && v.number in (0.0, 1.0))
    return is_bool ? v.number == 1.0 : fail("'$name' must be true or false")
end

# A single number is accepted as a vector of length 1, because MATLAB encodes such vectors as numbers.
function json_vector(v::JSONValue, name::String)
    v.kind === :number && return [v.number]
    v.kind === :array || fail("'$name' must be an array of numbers")
    return Float64[json_number(Float64, item, name) for item in v.items]
end

function check_keys(object::JSONValue, names::Vector{String})
    object.kind === :object || fail("Expected a JSON object")
    for key in object.keys
        key in names || fail("Unknown field '$key'. Supported fields: $(join(names, ", "))")
    end
    return nothing
end

# `S(f(1), f(2), ...)`. The call is written out because Julia does not infer long splatted tuples.
@generated function construct(f::F, ::Type{S}) where {F, S}
    return :(S($((:(f($i)) for i in 1:fieldcount(S))...)))
end

# Copy of `defaults` with the fields given in `object` replaced. All fields must have type `T`.
function replace_fields(defaults::S, ::Type{T}, object::JSONValue) where {S, T}
    names = String[String(name) for name in fieldnames(S)]
    check_keys(object, names)
    return construct(S) do i
        v = lookup(object, names[i])
        v === nothing ? getfield(defaults, i)::T : json_number(T, v, names[i])
    end
end

function write_json_string(io::IO, s::String)
    print(io, '"')
    for c in s
        if c == '"' || c == '\\'
            print(io, '\\', c)
        elseif c < ' '
            print(io, "\\u", string(UInt32(c); base = 16, pad = 4))
        else
            print(io, c)
        end
    end
    print(io, '"')
    return nothing
end

write_json(io::IO, ::Nothing) = print(io, "null")
write_json(io::IO, x::Union{Int, Float64}) = print(io, x)
write_json(io::IO, s::String) = write_json_string(io, s)

function write_json(io::IO, values::Vector)
    print(io, '[')
    for (i, x) in enumerate(values)
        i > 1 && print(io, ',')
        write_json(io, x)
    end
    print(io, ']')
    return nothing
end

function write_json(io::IO, name::String, value, separator::Char)
    print(io, separator)
    write_json_string(io, name)
    print(io, ':')
    write_json(io, value)
    return nothing
end
