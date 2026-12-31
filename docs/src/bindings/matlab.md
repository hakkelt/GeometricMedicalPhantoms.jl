# MATLAB

GeometricMedicalPhantoms provides a MATLAB toolbox at
`lib/matlab/toolbox/GeometricMedicalPhantoms.m`. The wrapper requires the [Command-Line Interface (CLI)](@ref) to be available on the system.

## Requirements

- MATLAB R2019b or newer
- The `geomphantoms` CLI executable installed on `PATH`, available under a local
  `app/build/bin/` build, or passed explicitly to the constructor

## Installation

### From GitHub Releases

Download and install the single platform-independent `.mltbx` from the
[latest release](https://github.com/hakkelt/GeometricMedicalPhantoms.jl/releases/latest):

```
GeometricMedicalPhantoms-matlab.mltbx
```

The toolbox does not bundle the CLI executable. Install a release binary or
build the CLI locally first.

### From source

Build the CLI locally, then add the toolbox directory to MATLAB's path and
create the wrapper:

```bash
julia --project=app -e 'using Pkg; Pkg.instantiate()'
julia --project=app app/build.jl
```

```matlab
addpath('/path/to/GeometricMedicalPhantoms/lib/matlab/toolbox')
lib = GeometricMedicalPhantoms('/path/to/geomphantoms');
disp(lib.version())   % e.g. "2.0.0"
```

If you are working from a local checkout of the repository, the constructor can
also auto-detect `app/build/bin/geomphantoms`:

```matlab
lib = GeometricMedicalPhantoms('/path/to/GeometricMedicalPhantoms');
```

## Loading and setup

The constructor resolves the CLI executable once per MATLAB session.

```matlab
lib = GeometricMedicalPhantoms();
disp(lib.version())
```

The wrapper writes temporary JSON and MAT files and invokes the CLI to generate
signals and phantoms.

## Basic usage

### Shepp-Logan phantom

```matlab
ti = lib.sheppLoganCtDefault();
phantom = lib.createSheppLoganPhantom3D(128, 128, 128, ti);

figure; imagesc(phantom(:,:,64)); colormap gray; axis image;
title('Shepp-Logan - axial z=64');

ti_mri = lib.sheppLoganMriDefault();
sl2d = lib.createSheppLoganPhantom2D(256, 256, lib.AXIS_AXIAL, 0.0, ti_mri);
```

### Tubes phantom

```matlab
tg = lib.tubesGeometryDefault();
ti = lib.tubesIntensitiesDefault();
ti.tube_fillings = [0.1 0.2 0.4 0.6 0.8 1.0];

tubes = lib.createTubesPhantom3D(256, 256, 128, tg, ti);
```

### Physiological signals

```matlab
phys = lib.respiratoryPhysiologyDefault();
phys.rr_var_amp = 0.05;
[t, sig] = lib.generateRespiratorySignal(60.0, 50.0, 15.0, phys);

cphys = lib.cardiacPhysiologyDefault();
[tc, lv, rv, la, ra] = lib.generateCardiacSignals(10.0, 500.0, 70.0, cphys);
```

### Dynamic torso phantom

```matlab
[~, resp] = lib.generateRespiratorySignal(10.0, 10.0, 15.0);
[~, lv, rv, la, ra] = lib.generateCardiacSignals(10.0, 10.0, 70.0);

torso4d = lib.createTorsoPhantom3D(64, 64, 64, ...
    'resp_signal', resp, ...
    'cardiac_lv', lv, 'cardiac_rv', rv, ...
    'cardiac_la', la, 'cardiac_ra', ra);
```

## Axis constants

| Property | Value | Plane |
|---|---|---|
| `lib.AXIS_AXIAL` | 0 | x / y (slice along z) |
| `lib.AXIS_CORONAL` | 1 | x / z (slice along y) |
| `lib.AXIS_SAGITTAL` | 2 | y / z (slice along x) |

## Data layout

Phantoms are returned as MATLAB `single` arrays, and masks as `logical` arrays. The memory layout is
column-major, which is native to both Julia and MATLAB, so no transposition is
needed.

## Troubleshooting

| Issue | Solution |
|---|---|
| `GeometricMedicalPhantoms` cannot be constructed | Ensure the `geomphantoms` executable is on `PATH`, in `app/build/bin`, or passed to the constructor |
| CLI launches fail inside MATLAB on Linux | Use the bundled CLI executable rather than a partial manual install so the wrapper can supply the correct runtime library paths |
| Toolbox installed but the class is not found | Add `lib/matlab/toolbox` to the MATLAB path or reinstall the toolbox |

## API reference

All methods belong to the `GeometricMedicalPhantoms` class.  Construct an
instance first:

```matlab
lib = GeometricMedicalPhantoms();
% or, to point at a specific CLI executable or bundle root:
lib = GeometricMedicalPhantoms('/path/to/GeometricMedicalPhantoms');
```

---

### Utility

#### `ver = lib.version()`

Returns the Julia package version as a character vector (e.g. `'2.0.0'`).

---

### Default-value factory methods

Each method returns a MATLAB struct populated with library defaults.
Modify individual fields before passing the struct to a generation function.
The functions also accept a struct with only some of the fields, for example
`struct('lung', 0.1)`. The other fields keep their default values, and an unknown
field is an error.

#### `phys = lib.respiratoryPhysiologyDefault()`

Returns a struct with the following fields (all `double`):

| Field | Default | Description |
|---|---|---|
| `min_volume` | 2.4 | Lung volume after the deepest expiration (L) |
| `max_volume` | 3.0 | Maximum lung volume (L) |
| `asym_amp` | 0.2 | Asymmetry harmonic amplitude (fraction) |
| `amp_mod_amp` | 0.15 | Amplitude modulation amplitude (fraction) |
| `amp_mod_freq` | 0.05 | Amplitude modulation frequency (Hz) |
| `rr_var_amp` | 0.03 | RR-rate variability amplitude (fraction) |
| `rr_var_freq` | 0.03 | RR-rate variability frequency (Hz) |

#### `phys = lib.cardiacPhysiologyDefault()`

Returns a struct with the following fields (all `double`):

| Field | Default | Description |
|---|---|---|
| `lv_edv` | 130 | LV end-diastolic volume (mL) |
| `lv_esv` | 55 | LV end-systolic volume (mL) |
| `rv_edv` | 140 | RV end-diastolic volume (mL) |
| `rv_esv` | 65 | RV end-systolic volume (mL) |
| `la_min` | 30 | LA minimum volume (mL) |
| `la_max` | 60 | LA maximum volume (mL) |
| `ra_min` | 30 | RA minimum volume (mL) |
| `ra_max` | 60 | RA maximum volume (mL) |
| `hr_var_amp` | 0.03 | HR variability amplitude (fraction) |
| `hr_var_freq` | 0.1 | HR variability frequency (Hz) |
| `v_amp_amp` | 0.0 | Ventricular amplitude-modulation amplitude |
| `v_amp_freq` | 0.08 | Ventricular amplitude-modulation frequency (Hz) |
| `a_amp_amp` | 0.02 | Atrial amplitude-modulation amplitude |
| `a_amp_freq` | 0.09 | Atrial amplitude-modulation frequency (Hz) |
| `bw_amp` | 0.0 | Baseline wander amplitude (mL) |
| `bw_freq` | 0.03 | Baseline wander frequency (Hz) |
| `s_frac_base` | 0.35 | Base systole fraction (0–1) |
| `s_frac_mod_amp` | 0.08 | Systole-fraction modulation amplitude |
| `s_frac_mod_freq` | 0.1 | Systole-fraction modulation frequency (Hz) |
| `ventricular_ejection_power` | 3.0 | Ventricular emptying sharpness |
| `lv_filling_power` | 2.2 | LV filling sharpness |
| `rv_filling_power` | 2.0 | RV filling sharpness |
| `atrial_fill_power` | 1.5 | Atrial filling sharpness |
| `atrial_emptying_power` | 3.0 | Atrial emptying sharpness |
| `atrial_phase_shift` | 0.7 | Atrial phase shift relative to ventricles |
| `atrial_bw_coupling` | 0.8 | Atrial baseline-wander coupling |
| `lv_kick_amp_frac` | 0.07 | LV atrial kick amplitude fraction |
| `lv_kick_center` | 0.92 | LV atrial kick centre (phase, 0–1) |
| `lv_kick_width` | 0.04 | LV atrial kick width (phase, 0–1) |
| `rv_kick_amp_frac` | 0.06 | RV atrial kick amplitude fraction |
| `rv_kick_center` | 0.92 | RV atrial kick centre |
| `rv_kick_width` | 0.05 | RV atrial kick width |
| `la_contr_amp_frac` | 0.15 | LA contraction amplitude fraction |
| `la_contr_center` | 0.95 | LA contraction centre |
| `la_contr_width` | 0.03 | LA contraction width |
| `ra_contr_amp_frac` | 0.12 | RA contraction amplitude fraction |
| `ra_contr_center` | 0.95 | RA contraction centre |
| `ra_contr_width` | 0.03 | RA contraction width |

#### `ti = lib.torsoIntensitiesDefault()`

Returns a struct for the torso phantom with the following fields:

| Field | Default | Tissue |
|---|---|---|
| `lung` | 0.08 | Lung |
| `heart` | 0.65 | Heart muscle |
| `vessels_blood` | 1.0 | Blood in vessels |
| `bones` | 0.85 | Bone |
| `liver` | 0.55 | Liver |
| `stomach` | 0.9 | Stomach |
| `body` | 0.25 | General body tissue |
| `lv_blood` | 0.98 | LV blood pool |
| `rv_blood` | 0.99 | RV blood pool |
| `la_blood` | 0.97 | LA blood pool |
| `ra_blood` | 0.96 | RA blood pool |

#### `tg = lib.tubesGeometryDefault()`

Returns a struct for the tubes phantom geometry:

| Field | Default | Description |
|---|---|---|
| `outer_radius` | 0.4 | Outer cylinder radius (unit: 10 cm) |
| `outer_height` | 0.8 | Outer cylinder height (unit: 10 cm) |
| `tubes_height_fraction` | 0.9 | Tube height relative to outer cylinder |
| `tube_wall_thickness` | 0.02 | Tube wall thickness (unit: 10 cm) |
| `gap_fraction` | 0.3 | Gap fraction between adjacent tubes |

#### `ti = lib.tubesIntensitiesDefault()`

Returns a struct with fields:

| Field | Default | Description |
|---|---|---|
| `outer_cylinder` | 0.25 | Intensity of the surrounding cylinder |
| `tube_wall` | 0.0 | Intensity of tube walls |
| `tube_fillings` | `[0.1 0.3 0.5 0.7 0.9 1.0]` | Row-vector of per-tube fill intensities |

#### `ti = lib.sheppLoganCtDefault()`

Returns a `SheppLoganIntensities` struct with the original Shepp & Logan (1974)
CT intensity increments for the 12 ellipsoids:
`skull`, `brain`, `right_big`, `left_big`, `top`, `middle_high`,
`bottom_left`, `middle_low`, `bottom_center`, `bottom_right`, `extra_1`, `extra_2`.

#### `ti = lib.sheppLoganMriDefault()`

Same struct layout as `sheppLoganCtDefault()`, but with Toft's MRI-adapted
intensity increments.

---

### Signal generation

#### `[t, signal] = lib.generateRespiratorySignal(duration, fs, rr)`
#### `[t, signal] = lib.generateRespiratorySignal(duration, fs, rr, phys)`

Generates a synthetic respiratory signal.

| Argument | Type | Description |
|---|---|---|
| `duration` | `double` | Total duration (s) |
| `fs` | `double` | Sampling frequency (Hz) |
| `rr` | `double` | Respiratory rate (breaths/min) |
| `phys` | struct (optional) | From `respiratoryPhysiologyDefault()` |

Returns:
- `t` — time vector (s), `1 × n double`
- `signal` — lung volume (L), `1 × n double`

#### `[t, lv, rv, la, ra] = lib.generateCardiacSignals(duration, fs, hr)`
#### `[t, lv, rv, la, ra] = lib.generateCardiacSignals(duration, fs, hr, phys)`

Generates cardiac chamber volume signals.

| Argument | Type | Description |
|---|---|---|
| `duration` | `double` | Total duration (s) |
| `fs` | `double` | Sampling frequency (Hz) |
| `hr` | `double` | Heart rate (beats/min) |
| `phys` | struct (optional) | From `cardiacPhysiologyDefault()` |

Returns `1 × n double` vectors:
- `t` — time (s)
- `lv` — left ventricle volume (mL)
- `rv` — right ventricle volume (mL)
- `la` — left atrium volume (mL)
- `ra` — right atrium volume (mL)

---

### Shepp-Logan phantom

#### `phantom = lib.createSheppLoganPhantom3D(nx, ny, nz)`
#### `phantom = lib.createSheppLoganPhantom3D(nx, ny, nz, ti, mask)`

Creates a 3-D Shepp-Logan phantom.  Returns a `single` array of size `nx × ny × nz`
in column-major order.  `ti` defaults to `sheppLoganCtDefault()`.

#### `slice = lib.createSheppLoganPhantom2D(nx, ny)`
#### `slice = lib.createSheppLoganPhantom2D(nx, ny, axis, slice_pos, ti, mask)`

Creates a 2-D Shepp-Logan slice.  Returns a `single` array of size `nx × ny`.

| Argument | Default | Description |
|---|---|---|
| `axis` | `AXIS_AXIAL` | Slice orientation (see axis constants) |
| `slice_pos` | `0.0` | Slice position along the perpendicular axis (cm) |
| `ti` | CT defaults | Intensity parameters |
| `mask` | `[]` | See [Masks](#Masks) |

---

### Tubes phantom

#### `phantom = lib.createTubesPhantom3D(nx, ny, nz)`
#### `phantom = lib.createTubesPhantom3D(nx, ny, nz, tg, ti, mask)`

Creates a 3-D tubes phantom.  Returns a `single` array of size `nx × ny × nz`.
`tg` defaults to `tubesGeometryDefault()`, `ti` to `tubesIntensitiesDefault()`.

#### `slice = lib.createTubesPhantom2D(nx, ny)`
#### `slice = lib.createTubesPhantom2D(nx, ny, axis, slice_pos, tg, ti, mask)`

Creates a 2-D tubes phantom slice.  Returns a `single` array of size `nx × ny`.
Argument defaults are the same as the 3-D version.

---

### Torso phantom

#### `phantom = lib.createTorsoPhantom3D(nx, ny, nz, Name, Value, ...)`

Creates a 3-D (static) or 4-D (dynamic) torso phantom.

| Name–value pair | Default | Description |
|---|---|---|
| `'intensities'` | `torsoIntensitiesDefault()` | Tissue intensities struct |
| `'mask'` | `[]` | See [Masks](#Masks) |
| `'resp_signal'` | `[]` | Lung volumes (1.2-6 L); sets number of frames |
| `'cardiac_lv'` | `[]` | LV volume signal (30-250 mL) |
| `'cardiac_rv'` | `[]` | RV volume signal (mL) |
| `'cardiac_la'` | `[]` | LA volume signal (mL) |
| `'cardiac_ra'` | `[]` | RA volume signal (mL) |

Returns a `single` array:
- `nx × ny × nz` for a static phantom (no signals provided)
- `nx × ny × nz × n_frames` for a dynamic phantom

#### `phantom = lib.createTorsoPhantom2D(nx, ny, axis, slice_pos, Name, Value, ...)`

Creates a 2-D torso slice, optionally with time.  `axis` defaults to
`AXIS_AXIAL`, `slice_pos` to `0.0`.  Name–value pairs are the same as the 3-D
version.  Returns a `single` array:
- `nx × ny` for a static slice
- `nx × ny × n_frames` for a dynamic slice

---

### Masks

With a mask, the methods return a `logical` array that is `true` for the voxels of the selected parts. A mask is a struct with
the fields of the intensities. Parts that are not given are not selected:

```matlab
lungs = lib.createTorsoPhantom3D(64, 64, 64, 'mask', struct('lung', true));
skull = lib.createSheppLoganPhantom3D(64, 64, 64, [], struct('skull', true));
second_tube = lib.createTubesPhantom3D(64, 64, 64, [], [], ...
    struct('tube_fillings', [false true false false false false]));
```

The length of `tube_fillings` sets the number of tubes, so it has to be the same as for the phantom. A mask cannot be
combined with intensities.
