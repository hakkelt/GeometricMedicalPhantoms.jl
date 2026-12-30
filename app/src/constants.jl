# Accepted values of `--format`, which are also the file extensions, and the formats that they mean
const FORMAT_ALIASES = Dict(
    "npy" => "npy",
    "mat" => "mat",
    "cfl" => "cfl",
    "hdr" => "cfl",
    "nifti" => "nifti",
    "nii" => "nifti",
    "png" => "png",
    "tiff" => "tiff",
    "tif" => "tiff",
    "gif" => "gif",
)

const PACKAGE_VERSION = string(pkgversion(GeometricMedicalPhantoms))
const JULIA_VERSION = string(VERSION)
