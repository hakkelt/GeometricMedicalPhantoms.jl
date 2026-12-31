# Command-line options. The strings before the fields are shown by `--help`.
#
# The parsers have no `@description` and the commands no `help`, because these wrap the help of the fields in
# another level of the same type, which Julia 1.12 cannot trim.

@parser struct PhantomOptions
    "Type of the phantom"
    type = arg(choice("TYPE", ["shepp-logan", "torso", "tubes"]))
    "Number of voxels, e.g. 256,256 or 256,256,128"
    size = option("--size", str("SIZE"))
    "Output path"
    out = option("--out", str("PATH"))
    "Field of view in cm, e.g. 30,30 or 30,30,30"
    fov = optional(option("--fov", str("FOV")))
    "Slice plane of 2D output and frame orientation of TIFF stacks"
    plane = optional(option("--plane", choice("PLANE", ["axial", "coronal", "sagittal"])))
    "Slice position in cm for 2D output (default: 0.0)"
    slice_position = optional(option("--slice-position", flt("CM")))
    "Output format (default: from the extension of the output path)"
    format = optional(option("--format", choice("FORMAT", sort!(collect(keys(FORMAT_ALIASES))))))
    "Path of the JSON metadata (default: <out>.json)"
    meta = optional(option("--meta", str("PATH")))
    "Do not write JSON metadata"
    no_meta = flag("--no-meta")
    "Intensity preset (ct, mri, default) or JSON (text or file path)"
    intensity = optional(option("--intensity", str("JSON")))
    "Mask as JSON (text or file path)"
    mask = optional(option("--mask", str("JSON")))
    "Geometry as JSON (text or file path)"
    geometry = optional(option("--geometry", str("JSON")))
    "JSON array of intensity objects (text or file path)"
    stack = optional(option("--stack", str("JSON")))
    "Respiratory signal (CSV, JSON, NPY or NPZ file)"
    resp_signal = optional(option("--resp-signal", str("PATH")))
    "Cardiac volumes (CSV or JSON file)"
    cardiac_signal = optional(option("--cardiac-signal", str("PATH")))
end

@parser struct SignalOptions
    "Type of the signal"
    type = arg(choice("TYPE", ["respiratory", "cardiac"]))
    "Output path"
    out = option("--out", str("PATH"))
    "Duration in seconds"
    duration = default(option("--duration", flt("SECONDS")), 10.0)
    "Sampling rate in Hz"
    fs = default(option("--fs", flt("HZ")), 24.0)
    "Breaths or heartbeats per minute (default: 15.0 or 70.0)"
    rate = optional(option("--rate", flt("RATE")))
    "Physiology as JSON (text or file path)"
    physiology = optional(option("--physiology", str("JSON")))
    "Output format (default: from the extension of the output path, or else csv)"
    format = optional(option("--format", choice("FORMAT", ["csv", "json", "npy"])))
end

const COMMANDS = or(
    command("phantom", lift(PhantomOptions)),
    command("signals", lift(SignalOptions)),
    command("info", @constant(:info)),
)
