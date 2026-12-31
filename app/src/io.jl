# The formats differ in the element types that they can store.
to_array(data::BitArray) = Array{Bool}(data)
to_array(data::Array) = data

# `plane` applies to TIFF files, and `voxel_size` in mm and `is_slice` to NIfTI files.
function save_output(
        path::String, format::String, data::AbstractArray;
        plane::Union{Nothing, Symbol} = nothing, voxel_size::NTuple{3, Float64} = (1.0, 1.0, 1.0),
        is_slice::Bool = ndims(data) == 2
    )
    if format == "npy"
        save_npz(path, (; phantom = to_array(data)))
    elseif format == "mat"
        save_mat(path, "phantom", to_array(data))
    elseif format == "cfl"
        save_cfl(path, data)
    elseif format == "nifti"
        save_nifti(path, to_array(data), voxel_size, is_slice)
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
