# Command-Line Interface (CLI)

GeometricMedicalPhantoms includes a command-line interface for generating phantoms and signals without writing Julia code. While the preferred method is to use the package within Julia programs for maximum flexibility, the CLI provides a convenient way to generate phantoms quickly.

## Installation

### Download Pre-built Binary (Recommended for CLI Usage)

Download the latest release for your platform from the
[Releases page](https://github.com/hakkelt/GeometricMedicalPhantoms.jl/releases/latest):

| Platform | Download |
|---|---|
| Linux x86-64 | [geomphantoms-linux-x86_64.tar.xz](https://github.com/hakkelt/GeometricMedicalPhantoms.jl/releases/latest/download/geomphantoms-linux-x86_64.tar.xz) |
| Linux aarch64 | [geomphantoms-linux-aarch64.tar.xz](https://github.com/hakkelt/GeometricMedicalPhantoms.jl/releases/latest/download/geomphantoms-linux-aarch64.tar.xz) |
| macOS x86-64 | [geomphantoms-macos-x86_64.tar.xz](https://github.com/hakkelt/GeometricMedicalPhantoms.jl/releases/latest/download/geomphantoms-macos-x86_64.tar.xz) |
| macOS aarch64 | [geomphantoms-macos-aarch64.tar.xz](https://github.com/hakkelt/GeometricMedicalPhantoms.jl/releases/latest/download/geomphantoms-macos-aarch64.tar.xz) |
| Windows x86-64 | [geomphantoms-windows-x86_64.zip](https://github.com/hakkelt/GeometricMedicalPhantoms.jl/releases/latest/download/geomphantoms-windows-x86_64.zip) |

!!! info "CPU architecture"
    You need x86_64 binaries for Intel/AMD CPUs and aarch64 binaries for Apple Silicon or ARM-based Linux systems. ARM-based Windows is not currently supported.

!!! info "System requirements"
    The Linux files need glibc 2.28 or newer, for example Debian 10, Ubuntu 20.04 or RHEL 8. The macOS files need macOS 11 or newer. On older systems, build the app from source as described below.

!!! tip "Quarantined binary on MacOS"
    Antivirus softwares may quarantine and/or block the downloaded binary on macOS.
    
    If you encounter a "damaged" error when running the CLI (e.g. `“libjulia.dylib” is damaged and can’t be opened. You should move it to the Bin.`), you can unquarantine it with:
    ```bash
    chmod -R u+w <some-path>/geomphantoms-macos-aarch64 && xattr -dr com.apple.quarantine <some-path>/geomphantoms-macos-aarch64
    ```

    You also might need to allow the app in _System Preferences → Security & Privacy → Security → Allow Anyway_. After that, you should be able to run the CLI without issues.

    For more info, see [this issue](https://github.com/hakkelt/GeometricMedicalPhantoms.jl/issues/30) that includes more context and screenshots.

Extract and run directly:

```bash
# Linux/macOS
<extracted path>/bin/geomphantoms info

# Windows
<extracted path>.\bin\geomphantoms.exe info
```

Note: The extracted folder takes about 130 MB, most of which is the bundled Julia runtime.

Optionally you can add to your PATH for easier access.

## Building from Source

The CLI is shipped as a separate app in `app/` to avoid adding dependencies to the core package. To build it yourself with Julia 1.13, install [JuliaC.jl](https://github.com/JuliaLang/JuliaC.jl) in the global environment and run:

```bash
julia -e 'using Pkg; Pkg.add(name="JuliaC", version="0.3.1")'
julia --project=./app -e 'using Pkg; Pkg.instantiate()'
JULIA_CPU_TARGET=native julia --project=./app app/build.jl
```

The build uses `--trim=safe`, which leaves out all code that the app cannot reach. It fails if a call in the app cannot be resolved at compile time.

The executable will be in `app/build/bin/geomphantoms`.

## Basic Usage

```bash
geomphantoms info
geomphantoms phantom shepp-logan --size 256,256 --plane axial --out shepp.npy
geomphantoms phantom shepp-logan --size 256,256 --fov 24,24 --plane axial --out shepp_zoomed.npy
```

Run `geomphantoms --help` for the list of commands, and `geomphantoms phantom --help` or `geomphantoms signals --help` for the options. The help is written to stderr. Options can be given in any order, as `--option value` or `--option=value`. Each option can be given only once, and its name must be written in full.

## Phantom Generation

```bash
# 2D Shepp-Logan slice
geomphantoms phantom shepp-logan --size 256,256 --plane axial --out shepp.npy

# 3D Torso volume
geomphantoms phantom torso --size 128,128,128 --out torso.mat

# 2D Shepp-Logan with explicit field of view (cm)
geomphantoms phantom shepp-logan --size 256,256 --fov 24,24 --plane axial --out shepp_zoomed.npy

# Tubes with custom intensities
geomphantoms phantom tubes --size 256,256,256 \
  --intensity '{"outer_cylinder":0.3,"tube_fillings":[0.2,0.4,0.6,0.8,1.0]}' \
  --out tubes.npy
```

## Output Formats

Supported outputs:

- `npy`
- `mat`
- `cfl/hdr` (BART): use a base path without extension, e.g. `--out ./phantom`
- `nifti` (`.nii` or `.nii.gz`)
- `png` (2D only)
- `tiff` (multi-page for 3D/4D; frame plane follows `--plane`, default `axial`)
- `gif` (multi-frame 2D only)

Masks are stored as logical arrays in `npy` and `mat` files, and as 8-bit integers (0 or 1) in `nifti` files.

NIfTI files contain the voxel size in mm. The thickness of a slice is not defined and is given as 1 mm. The time is always the fourth dimension, so a slice with motion has the size `(nx, ny, 1, nt)`.

If `--format` is omitted, it is inferred from the `--out` extension. For BART output, always pass the base path and set `--format cfl`.

## Signals

```bash
# Respiratory signal
geomphantoms signals respiratory --duration 10 --fs 24 --rate 12 --out resp.csv

# Cardiac signal
geomphantoms signals cardiac --duration 10 --fs 100 --rate 70 --out cardiac.json
```

## Metadata

By default, a JSON sidecar is written to `<out>.json`. Disable it with `--no-meta` or specify a custom path with `--meta`.

---

## API Reference

This section provides a complete reference for all CLI commands, arguments, and options.

### Global Commands

#### `info`

Display version and system information.

```bash
geomphantoms info
```

**Output:**
- Package version
- Julia version

**Exit Code:** 0

---

### `phantom` Command

Generate phantom images.

```bash
geomphantoms phantom <type> --size <dimensions> --out <path> [options]
```

#### Phantom Types

- **`shepp-logan`** - Classic Shepp-Logan head phantom for testing imaging algorithms
- **`torso`** - Anatomical torso phantom with heart, lungs, liver, kidneys, and spine
- **`tubes`** - Cylindrical tubes phantom for resolution testing

#### Required Arguments

| Argument | Description | Format |
|----------|-------------|--------|
| `<type>` | Phantom type | One of: `shepp-logan`, `torso`, `tubes` |
| `--size` | Voxel dimensions | Comma-separated integers: `nx,ny` (2D) or `nx,ny,nz` (3D) |
| `--out` | Output file path | File path with extension |

`--size` controls the matrix size, while `--fov` (below) controls the physical extent in centimeters.

#### Optional Arguments

| Option | Description | Type | Default | Notes |
|--------|-------------|------|---------|-------|
| `--fov` | Field of view in cm | String | Phantom-specific default | Comma-separated numbers: `fx,fy` (2D) or `fx,fy,fz` (3D). Dimensionality must match `--size`. |
| `--plane` | Slice plane for 2D output and TIFF frame orientation for 3D/4D output | String | `axial` for 2D; `axial` for TIFF if omitted | One of: `axial`, `coronal`, `sagittal` |
| `--slice-position` | Slice position in cm | Float | `0.0` | Position along the slice axis. Only for 2D output |
| `--format` | Output format | String | Inferred from extension | One of: `npy`, `mat`, `cfl`, `nifti`, `png`, `tiff`, `gif` |
| `--meta` | Metadata JSON path | String | `<out>.json` | Custom location for metadata |
| `--no-meta` | Disable metadata output | Flag | `false` | Skips JSON sidecar creation |
| `--intensity` | Intensity specification | String/JSON | Default preset | See [Intensity Specification](#intensity-specification) |
| `--mask` | Mask specification | String/JSON | No masking | See [Mask Specification](#mask-specification). Cannot be combined with `--intensity` |
| `--geometry` | Geometry specification | String/JSON | Default geometry | See [Geometry Specification](#geometry-specification) |
| `--stack` | Stack of intensity sets | String/JSON | Single intensity | See [Stack Specification](#stack-specification). Cannot be combined with `--intensity` or `--mask` |
| `--resp-signal` | Respiratory signal file | File path | No motion | CSV, JSON, or NPY file |
| `--cardiac-signal` | Cardiac volumes file | File path | No motion | CSV or JSON file |

#### Output Formats

| Format | Extension | Dimensions | Description |
|--------|-----------|------------|-------------|
| `npy` | `.npy` | 2D, 3D, 4D | NumPy format (default) |
| `mat` | `.mat` | 2D, 3D, 4D | MATLAB format |
| `cfl`/`hdr` | `.cfl` + `.hdr` | 2D, 3D, 4D | BART format (use base path without extension) |
| `nifti` | `.nii`, `.nii.gz` | 2D, 3D, 4D | NIfTI format (compressed supported) |
| `png` | `.png` | 2D only | PNG image (auto-scaled to 8-bit) |
| `tiff` | `.tif`, `.tiff` | 2D, 3D, 4D | TIFF format (multi-page for 3D/4D; frame plane controlled by `--plane`) |
| `gif` | `.gif` | 2D only | GIF image (multi-frame for dynamic phantoms) |

**Format Inference:** If `--format` is omitted, the format is inferred from the `--out` extension.

**BART Format Special Case:** For BART output, provide the base path without extension:
```bash
geomphantoms phantom torso --size 128,128,128 --format cfl --out ./phantom
# Creates: ./phantom.cfl and ./phantom.hdr
```

#### Intensity Specification

The `--intensity` option controls tissue intensities. It accepts:

1. **Preset names** (case-insensitive):
   - `ct` (default), `mri` (for Shepp-Logan)
   - Presets vary by phantom type

2. **JSON string**:
   ```bash
   --intensity '{"outer_cylinder":0.3,"tube_fillings":[0.2,0.4,0.6,0.8,1.0]}'
   ```

3. **JSON file path**:
   ```bash
   --intensity /path/to/intensity.json
   ```

**Format:** JSON object with phantom-specific keys. See phantom-specific documentation for available keys. Keys that are
not given keep their default values, which are the `ct` values for the Shepp-Logan phantom.

#### Mask Specification

The `--mask` option creates a mask of the selected parts instead of an intensity image. It accepts:

1. **JSON string**:
   ```bash
   --mask '{"heart":true,"lung":false}'
   ```

2. **JSON file path**:
   ```bash
   --mask /path/to/mask.json
   ```

**Format:** JSON object with the fields of the intensities and boolean values. Parts that are not given are not selected.

For the tubes phantom, `tube_fillings` is an array with one value for each tube, for example
`{"tube_fillings": [false, true, false, false, false, false]}`. Its length sets the number of tubes, which is 6 if the
field is not given.

#### Geometry Specification

The `--geometry` option (tubes phantom only) customizes geometric parameters:

1. **JSON string**:
   ```bash
   --geometry '{"outer_radius":0.45,"gap_fraction":0.2}'
   ```

2. **JSON file path**:
   ```bash
   --geometry /path/to/geometry.json
   ```

**Format:** JSON object with geometry parameters specific to the phantom type.

#### Stack Specification

The `--stack` option (tubes phantom only) provides a stack of intensity sets:

1. **JSON array string**:
   ```bash
   --stack '[{"outer_cylinder":0.3},{"outer_cylinder":0.5}]'
   ```

2. **JSON file path**:
   ```bash
   --stack /path/to/stack.json
   ```

**Format:** JSON array of intensity objects.

#### Signal File Formats

**Respiratory Signal:**
- **CSV**: `t,signal` columns (time first; optional header accepted)
- **JSON**: `{"signal": [values]}` or `{"t": [times], "signal": [values]}`
- **NPY**: 1D NumPy array, or an NPZ archive with the array `signal`, such as the output of `geomphantoms signals respiratory`

**Cardiac Signal:**
- **CSV**: `t,lv,rv,la,ra` (time first; optional header accepted)
- **JSON**: `{"lv": [values], "rv": [values], "la": [values], "ra": [values]}`

**Important:** Respiratory and cardiac signals must have the same length when both are provided.

---

### `signals` Command

Generate physiological signals (respiratory or cardiac).

```bash
geomphantoms signals <type> --out <path> [options]
```

#### Signal Types

- **`respiratory`** - Respiratory motion signal
- **`cardiac`** - Cardiac volumetric signals (LV, RV, LA, RA)

#### Required Arguments

| Argument | Description | Format |
|----------|-------------|--------|
| `<type>` | Signal type | One of: `respiratory`, `cardiac` |
| `--out` | Output file path | File path with extension |

#### Optional Arguments

| Option | Description | Type | Default | Notes |
|--------|-------------|------|---------|-------|
| `--duration` | Duration in seconds | Float | `10.0` | Total signal length |
| `--fs` | Sampling frequency in Hz | Float | `24.0` | Samples per second |
| `--rate` | Physiological rate | Float | `15.0` (resp) / `70.0` (cardiac) | Breaths/min or beats/min |
| `--physiology` | Physiology parameters | String/JSON | Default physiology | See [Physiology Specification](#physiology-specification) |
| `--format` | Output format | String | Inferred from extension | One of: `csv`, `json`, `npy` |

#### Signal Output Formats

| Format | Extension | Content |
|--------|-----------|---------|
| `csv` | `.csv` | Time series with headers |
| `json` | `.json` | JSON object with named fields |
| `npy` | `.npy` | NumPy archive with the arrays `t` and `signal` (respiratory only) |

**Respiratory CSV Output:**
```csv
t,signal
0.0,2.7
0.041667,2.724
...
```

**Cardiac CSV Output:**
```csv
t,lv,rv,la,ra
0.0,85.0,70.0,55.0,45.0
0.041667,87.3,71.2,56.1,46.0
...
```

**Respiratory JSON Output:**
```json
{
  "t": [0.0, 0.041667, ...],
  "signal": [2.7, 2.724, ...]
}
```

**Cardiac JSON Output:**
```json
{
  "t": [0.0, 0.01, ...],
  "lv": [85.0, 87.3, ...],
  "rv": [70.0, 71.2, ...],
  "la": [55.0, 56.1, ...],
  "ra": [45.0, 46.0, ...]
}
```

#### Physiology Specification

The `--physiology` option customizes physiological parameters:

1. **JSON string**:
   ```bash
   --physiology '{"min_volume":1.5,"max_volume":4.0}'
   ```

2. **JSON file path**:
   ```bash
   --physiology /path/to/physiology.json
   ```

The keys are the field names of [`RespiratoryPhysiology`](@ref) and [`CardiacPhysiology`](@ref), for example `min_volume` and `max_volume` for the lung volumes, or `lv_edv` and `lv_esv` for the volumes of the left ventricle. An unknown key is an error, and the message lists all keys.

---

### Metadata JSON Format

When metadata is enabled (default), a JSON sidecar file is created with the following structure:

```json
{
  "command": "phantom",
  "type": "torso",
  "size": [128, 128, 128],
  "fov": [30.0, 30.0, 30.0],
  "plane": null,
  "slice_position": null,
  "intensity": "{\"lung\": 0.1}",
  "mask": null,
  "geometry": null,
  "stack": null,
  "resp_signal": "resp.csv",
  "cardiac_signal": null,
  "format": "nifti",
  "output": "/path/to/output.nii.gz",
  "timestamp": "2026-02-10T15:30:45",
  "package_version": "2.0.0",
  "julia_version": "1.12.4"
}
```

**Fields:**
- `command` - CLI command used, always `phantom`
- `type` - Phantom type
- `size` - Array dimensions
- `fov` - Field of view in cm
- `plane` - Selected plane; used for 2D slicing and TIFF frame orientation
- `slice_position` - Slice position in cm, `null` for volumes
- `intensity`, `mask`, `geometry`, `stack`, `resp_signal`, `cardiac_signal` - Values of the options as given on the command line, or `null`
- `format` - Output format
- `output` - Output file path
- `timestamp` - ISO 8601 timestamp
- `package_version` - GeometricMedicalPhantoms version
- `julia_version` - Julia version used

---

### Exit Codes

| Code | Meaning |
|------|---------|
| `0` | Success |
| `1` | Error while running the command, for example an unsupported combination of options, invalid JSON or a file that cannot be read or written |
| `2` | Invalid command line, for example an unknown or missing option, or a value of the wrong type |

Error messages are written to stderr.

---

### Examples

#### Basic Phantom Generation

```bash
# 2D axial Shepp-Logan (256×256)
geomphantoms phantom shepp-logan --size 256,256 --plane axial --out shepp.npy

# 3D torso (128×128×128)
geomphantoms phantom torso --size 128,128,128 --out torso.mat

# Coronal slice of tubes
geomphantoms phantom tubes --size 256,256 --plane coronal --out tubes.png
```

#### Custom Intensities

```bash
# Shepp-Logan with CT intensities
geomphantoms phantom shepp-logan --size 256,256 --plane axial \
  --intensity ct --out shepp_ct.npy

# Tubes with custom filling intensities
geomphantoms phantom tubes --size 256,256,256 \
  --intensity '{"outer_cylinder":0.3,"tube_fillings":[0.2,0.4,0.6,0.8,1.0]}' \
  --out tubes.npy
```

#### Multiple Output Formats

```bash
# NIfTI with compression
geomphantoms phantom torso --size 128,128,128 --out torso.nii.gz

# BART format
geomphantoms phantom torso --size 128,128,128 --format cfl --out phantom_base

# Multi-page TIFF (axial frames by default)
geomphantoms phantom torso --size 128,128,128 --out torso.tiff

# Multi-page TIFF with coronal frames
geomphantoms phantom torso --size 128,128,128 --plane coronal --out torso_coronal.tiff
```

#### Dynamic Phantoms with Motion

```bash
# Generate respiratory signal
geomphantoms signals respiratory --duration 10 --fs 24 --rate 15 --out resp.csv

# Generate cardiac signal
geomphantoms signals cardiac --duration 10 --fs 100 --rate 70 --out cardiac.json

# Create torso with respiratory motion
geomphantoms phantom torso --size 128,128,128 \
  --resp-signal resp.csv --out torso_resp.npy

# Create torso with both respiratory and cardiac motion
geomphantoms phantom torso --size 128,128,128 \
  --resp-signal resp.csv --cardiac-signal cardiac.json \
  --out torso_dynamic.npy
```

#### Signal Generation

```bash
# Respiratory signal, 30 seconds at 24 Hz, 12 breaths/min
geomphantoms signals respiratory --duration 30 --fs 24 --rate 12 --out resp.csv

# Cardiac signal, 10 seconds at 100 Hz, 75 beats/min
geomphantoms signals cardiac --duration 10 --fs 100 --rate 75 --out cardiac.json

# Respiratory signal with custom physiology
geomphantoms signals respiratory --duration 10 --fs 24 \
  --physiology '{"min_volume":1.5,"max_volume":4.0}' --out resp.csv
```

#### Metadata Control

```bash
# Disable metadata
geomphantoms phantom shepp-logan --size 256,256 --plane axial \
  --out shepp.npy --no-meta

# Custom metadata path
geomphantoms phantom torso --size 128,128,128 --out torso.mat \
  --meta ./metadata/torso_info.json
```

---

### Tips and Best Practices

1. **Format Inference:** Let the CLI infer the format from the file extension when possible:
   ```bash
   geomphantoms phantom shepp-logan --size 256,256 --plane axial --out shepp.npy
   # Format is inferred as 'npy'
   ```

2. **BART Format:** Always provide the base path without extension when using BART format:
   ```bash
   geomphantoms phantom torso --size 128,128,128 --format cfl --out phantom
   # Creates phantom.cfl and phantom.hdr
   ```

3. **Plane behavior:** `--plane` controls 2D slice orientation and TIFF frame orientation for 3D/4D outputs:
   ```bash
   # 2D (defaults to axial if omitted)
   geomphantoms phantom shepp-logan --size 256,256 --plane axial --out shepp.npy
   
   # 3D TIFF with coronal frames
   geomphantoms phantom torso --size 128,128,128 --plane coronal --out torso.tiff
   ```

4. **Signal Length Matching:** When using both respiratory and cardiac signals, ensure they have the same number of samples:
   ```bash
   # Both 10 seconds at different sampling rates is OK if they end up with same length
   geomphantoms signals respiratory --duration 10 --fs 24 --out resp.csv
   geomphantoms signals cardiac --duration 10 --fs 24 --out cardiac.csv
   ```

5. **Large Volumes:** For large 3D volumes, use compressed formats:
   ```bash
   geomphantoms phantom torso --size 512,512,512 --out torso.nii.gz
   ```

6. **Multi-page TIFF:** For 3D data that needs to be opened in standard image viewers, use `--plane` to choose frame orientation:
   ```bash
   geomphantoms phantom torso --size 256,256,256 --out torso.tiff
   # Creates multi-page TIFF with axial frames (default)

   geomphantoms phantom torso --size 256,256,256 --plane coronal --out torso_coronal.tiff
   # Creates multi-page TIFF with coronal frames
   ```

7. **Version Information:** Check the version before reporting issues:
   ```bash
   geomphantoms info
   ```
