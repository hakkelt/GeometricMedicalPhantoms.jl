module GeometricMedicalPhantomsApp

export main

using CodecZlib: DeflateDecompressor, GzipCompressorStream, ZlibCompressor, transcode
using GeometricMedicalPhantoms
using JSON: JSON
using NIfTI: NIVolume
using OptParse
using PrecompileTools: @compile_workload
using ThreadingUtilities: ThreadTask
using Zlib_jll: libz

include("constants.jl")
include("utils.jl")
include("json.jl")
include("options.jl")
include("binary.jl")
include("npz.jl")
include("mat.jl")
include("nifti.jl")
include("cfl.jl")
include("images.jl")
include("io.jl")
include("signals.jl")
include("phantoms.jl")
include("cli.jl")
include("precompile.jl")

# Polyester starts its worker threads with this method through a `Task`, which trimming does not follow.
# Without the entry point, the trimmed executable fails when it runs with several threads. It has no effect
# in a dependency of the app.
Base.Experimental.entrypoint(Tuple{ThreadTask})

end
