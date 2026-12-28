const PHANTOM_TYPES = ["shepp-logan", "torso", "tubes"]
const SIGNAL_TYPES = ["respiratory", "cardiac"]
const SUPPORTED_OUTPUT_FORMATS = ["npy", "mat", "cfl", "nifti", "png", "tiff", "gif"]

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
