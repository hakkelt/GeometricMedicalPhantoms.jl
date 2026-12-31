# BART stores complex numbers in `<path>.cfl` and the 16 dimensions in `<path>.hdr`.
function save_cfl(path::String, data::AbstractArray)
    if endswith(lowercase(path), ".cfl") || endswith(lowercase(path), ".hdr")
        fail("For BART output, provide the base path without extension.")
    end
    write_file(string(path, ".cfl")) do io
        # Converts in blocks, because the complex copy of a large phantom takes twice its memory.
        foreach(block -> write(io, ComplexF32.(block)), Iterators.partition(vec(data), 2^16))
    end
    # The header comes last, so that it exists only for complete data.
    write_file(string(path, ".hdr")) do io
        println(io, "# Dimensions")
        println(io, join([size(data, d) for d in 1:16], ' '))
    end
    return nothing
end
