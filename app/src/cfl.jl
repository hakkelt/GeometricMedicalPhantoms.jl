# BART stores complex numbers in `<path>.cfl` and the 16 dimensions in `<path>.hdr`.
function save_cfl(path::String, data::AbstractArray)
    if endswith(lowercase(path), ".cfl") || endswith(lowercase(path), ".hdr")
        fail("For BART output, provide the base path without extension.")
    end
    write_file(string(path, ".hdr")) do io
        println(io, "# Dimensions")
        println(io, join([size(data, d) for d in 1:16], ' '))
    end
    write_file(io -> write(io, ComplexF32.(data)), string(path, ".cfl"))
    return nothing
end
