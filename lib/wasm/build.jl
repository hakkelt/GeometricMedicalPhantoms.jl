# Compiles the C interface into a WebAssembly module, on Linux x86-64:
#   julia --project=lib/wasm -e 'using Pkg; Pkg.instantiate()'
#   julia --project=lib/wasm lib/wasm/build.jl
#
# The Julia release must be one that Whisk has a WebAssembly runtime for, such as 1.13.4 or 1.13.5.
using GeometricMedicalPhantoms
using Whisk

include("../licenses/collect.jl")

const LIB = joinpath(@__DIR__, "..")
const DIST = joinpath(LIB, "javascript", "dist")

# Every function of the C interface except those of threads.c, since the module runs on one thread
source = read(joinpath(LIB, "src", "GeometricMedicalPhantomsLib.jl"), String)
names = [m[1] for m in eachmatch(r"^Base\.@ccallable function (gmp_\w+)"m, source)]
exports = [filter(!startswith("gmp_julia_"), names); "malloc"; "free"]

mktempdir() do dir
    Whisk.build(joinpath(@__DIR__, "geomphantoms.jl"), dir; exports, project = @__DIR__)
    mkpath(DIST)
    for name in ("geomphantoms.wasm", "whisk.mjs")
        cp(joinpath(dir, name), joinpath(DIST, name); force = true)
    end
end
cp(joinpath(pkgdir(Whisk), "LICENSE"), joinpath(DIST, "LICENSE-Whisk"); force = true)
cp(joinpath(pkgdir(Whisk), "substrate", "THIRD_PARTY.md"), joinpath(DIST, "THIRD_PARTY.md"); force = true)

copy_text(joinpath(LIB, "..", "LICENSE"), joinpath(DIST, "LICENSE"))
library = Pkg.dependencies()[Pkg.project().dependencies["GeometricMedicalPhantomsLib"]]
collect_package_licenses(joinpath(DIST, "julia-packages"), values(library.dependencies))

# The client lays out the parameters in memory in the order of the fields.
open(joinpath(DIST, "fields.js"), "w") do io
    println(io, "// Written by lib/wasm/build.jl")
    for T in (SheppLoganIntensities, TorsoIntensities, TubesGeometry, RespiratoryPhysiology, CardiacPhysiology)
        fields = join(("'$name'" for name in fieldnames(T)), ", ")
        println(io, "export const $(nameof(T)) = [$fields];")
    end
end
