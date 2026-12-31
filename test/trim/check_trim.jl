# Checks that the app, the C library and `draw!` compile with `juliac --trim=safe`, without building them.
# Requires Julia 1.13 or later:
#   julia --project=test/trim -e 'using Pkg; Pkg.instantiate()'
#   julia --project=test/trim test/trim/check_trim.jl
using GeometricMedicalPhantoms: GeometricMedicalPhantoms, draw!
using GeometricMedicalPhantomsApp
using GeometricMedicalPhantomsLib
using TrimTrace

const LIB = GeometricMedicalPhantomsLib

# The C functions are all functions of the library with the prefix `gmp_`.
c_functions = [getglobal(LIB, name) for name in names(LIB; all = true) if startswith(string(name), "gmp_")]
isempty(c_functions) && error("no C functions found in the library")

signature(f, argtypes) = Meta.parse("Tuple{" * join(["typeof($(parentmodule(f)).$(nameof(f)))"; string.(argtypes)], ", ") * "}")
signatures = [signature(f, only(methods(f)).sig.parameters[2:end]) for f in c_functions]
push!(signatures, signature(GeometricMedicalPhantomsApp.main, [Vector{String}]))

# Axes of different types
range_type = typeof(range(-1.0, 1.0, length = 8))
push!(signatures, signature(draw!, [Array{Float64, 3}, Vector{Float64}, Vector{Float64}, range_type, "GeometricMedicalPhantoms.Ellipsoid{Float64, Float64}"]))

result = check(GeometricMedicalPhantomsApp, signatures; project = @__DIR__)
display(result)
if !passed(result)
    println(read(result.log, String))
    exit(1)
end
