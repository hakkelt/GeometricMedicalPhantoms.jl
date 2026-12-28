# The formats differ in the element types that they can store.
to_array(data::BitArray) = Array{Bool}(data)
to_array(data::Array) = data

function save_output(path::String, format::String, data::AbstractArray; plane::Union{Nothing, Symbol} = nothing)
    if format == "npy"
        save_npz(path, ["phantom"], [to_array(data)])
    elseif format == "mat"
        save_mat(path, "phantom", to_array(data))
    elseif format == "cfl"
        save_cfl(path, data)
    elseif format == "nifti"
        save_nifti(path, to_array(data))
    elseif format == "png"
        save_png(path, data)
    elseif format == "tiff"
        save_tiff(path, data; plane)
    elseif format == "gif"
        save_gif(path, data)
    else
        fail("Unsupported output format: $format")
    end
    return nothing
end
