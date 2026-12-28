const JSONValue = JSON.LazyValue{String}

# Option values can be JSON text or the path of a JSON file.
function read_json_option(value::String)
    is_json = startswith(lstrip(value), '{') || startswith(lstrip(value), '[')
    return parse_json(is_json || !isfile(value) ? value : read(value, String))
end

function parse_json(text::String)
    JSON.isvalidjson(text) || fail("Invalid JSON: $(first(text, 60))")
    return JSON.lazy(text)
end

is_json_type(json::JSONValue, type) = JSON.gettype(json) == type

# Adds the members of a JSON object or array to a collection. This is not a function, because Julia does not
# specialize `foreach(f, json)` for functions, and trimming requires that.
struct Collector{C}
    collection::C
end

function (c::Collector)(member)
    # JSON.jl passes pairs for objects and values for arrays, which the compiler cannot tell apart.
    member isa eltype(c.collection) && push!(c.collection, member)
    return nothing
end

# `collection` is a dictionary for an object and a vector for an array.
function collect_members(collection, json::JSONValue)
    foreach(Collector(collection), json)
    return collection
end

# The fields of a JSON object. The last one counts if a name is repeated.
function json_fields(json::JSONValue)
    is_json_type(json, JSON.JSONTypes.OBJECT) || fail("Expected a JSON object")
    return collect_members(Dict{String, JSONValue}(), json)
end

function json_fields(json::JSONValue, supported::Vector{String})
    fields = json_fields(json)
    for name in keys(fields)
        name in supported || fail("Unknown field '$name'. Supported fields: $(join(supported, ", "))")
    end
    return fields
end

json_items(json::JSONValue) = collect_members(JSONValue[], json)

function json_value(::Type{Float64}, json::JSONValue, name::String)
    is_json_type(json, JSON.JSONTypes.NUMBER) || fail("'$name' must be a number")
    return JSON.parse(json, Float64)
end

# 0 and 1 are accepted too.
function json_value(::Type{Bool}, json::JSONValue, name::String)
    is_json_type(json, JSON.JSONTypes.TRUE) && return true
    is_json_type(json, JSON.JSONTypes.FALSE) && return false
    if is_json_type(json, JSON.JSONTypes.NUMBER)
        number = JSON.parse(json, Float64)
        number in (0.0, 1.0) && return number == 1.0
    end
    return fail("'$name' must be true or false")
end

# A single number is accepted as a vector of length 1, because MATLAB encodes such vectors as numbers.
function json_value(::Type{Vector{Float64}}, json::JSONValue, name::String)
    is_json_type(json, JSON.JSONTypes.NUMBER) && return [JSON.parse(json, Float64)]
    is_json_type(json, JSON.JSONTypes.ARRAY) || fail("'$name' must be an array of numbers")
    return Float64[json_value(Float64, item, name) for item in json_items(json)]
end

# `S(f(1), f(2), ...)`. The call is written out because Julia does not infer long splatted tuples.
@generated function construct(f::F, ::Type{S}) where {F, S}
    return :(S($((:(f(Val($i))) for i in 1:fieldcount(S))...)))
end

# Copy of `defaults` with the fields given in `json` replaced.
function replace_fields(defaults::S, json::JSONValue) where {S}
    names = String[String(name) for name in fieldnames(S)]
    fields = json_fields(json, names)
    function field(::Val{i}) where {i}
        haskey(fields, names[i]) || return getfield(defaults, i)
        return json_value(fieldtype(S, i), fields[names[i]], names[i])
    end
    return construct(field, S)
end
