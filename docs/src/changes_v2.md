# Changes from 1.0 to 2.0

This page lists the changes between versions 1.0.0 and 2.0.0 that matter to users of the package. The [GitHub releases](https://github.com/hakkelt/GeometricMedicalPhantoms.jl/releases) list all changes of each version.

## Upgrading

The major version was increased because the images of tubes and torso phantoms differ from those of 1.x, and because static torso phantoms have fewer dimensions. The function `gmp_cleanup` of the C library, which had no effect, was removed. Delete the calls of it.

| Upgrading from | What to check |
|----------------|---------------|
| Any 1.x version | All images of torso phantoms changed: the heart and the vessels are mirrored (see [Position of the heart](@ref)), and the volumes are different with `cardiac_volumes` (see [Heart and lung volumes](@ref)). Regenerate stored reference images. All images of tubes phantoms changed too, as described below. The images of Shepp-Logan phantoms are the same as in 1.1. |
| Any 1.x version | `TubesMask()` selects no part by default, like the masks of the other phantoms. It selected all parts in 1.x. Pass the parts to select, for example `TubesMask(outer_cylinder = true, tube_wall = true, tube_fillings = fill(true, 6))`. |
| Any 1.x version | Static torso phantoms have no time dimension: `create_torso_phantom(nx, ny, nz)` has the size `(nx, ny, nz)` instead of `(nx, ny, nz, 1)`, and a slice has the size `(nx, ny)`. Indexing with `phantom[:, :, :, 1]` still works, but code that needs four sizes does not. With a motion signal, the time dimension is always present. The same applies to the Python functions and to the files that the command-line app writes. |
| Any 1.x version | [`create_tubes_phantom`](@ref) samples the voxel centers like the other phantoms, so all images change slightly. In 1.x the samples spanned the field of view from edge to edge. |
| Any 1.x version | `tube_wall_thickness` is the thickness of the entire tube wall. In 1.x it applied only to the ends of the tubes, and `gap_fraction` determined the wall on the side. The new default of 0.02 (2 mm) keeps the side walls of the default phantom. A wall that leaves no room for the filling is an error. |
| Any 1.x version | A vector of intensities with one element adds a frame dimension to tubes phantoms, and tubes masks are of type `BitArray`. |
| Any 1.x version | `SheppLoganIntensities()` has the CT values as defaults instead of zeros. Pass zeros explicitly for the ellipsoids to leave out. The same applies to the Python class and to the JSON value of `--intensity` in the command-line app. |
| Any 1.x version | `TissueIntensities` and `TissueMask` are called [`TorsoIntensities`](@ref) and [`TorsoMask`](@ref), like the types of the other phantoms. The masks of all phantoms are functions that return the intensity type with `Bool` fields; use `TorsoIntensities{Bool}` for dispatch. The abstract type `AbstractTissueParameters` is gone. In Python, the classes have the new names too, the torso functions take `intensities` instead of `tissue`, and `tissue_intensities_default` is called `torso_intensities_default`. The same applies to MATLAB (`'intensities'`, `torsoIntensitiesDefault`) and C (`GmpTorsoIntensities`, `GmpTorsoMask`, `gmp_torso_intensities_default`). |
| Any 1.x version | The keywords `ti` and `tg` are called `intensities` and `geometry`: `create_tubes_phantom(nx, ny, nz; geometry = TubesGeometry(), intensities = TubesIntensities())`. |
| Any 1.x version | The rates of the signal generators are keywords: `generate_respiratory_signal(duration, fs; respiratory_rate = 15)` and `generate_cardiac_signals(duration, fs; heart_rate = 70)`. The Python functions have the same parameter names and still accept them by position. |
| Any 1.x version | Both signal generators cover 10 s at 50 Hz by default, so their signals can be combined. The defaults were 60 s at 50 Hz for the respiratory signal and 10 s at 500 Hz for the cardiac signals. |
| Any 1.x version | The fields `minL` and `maxL` of [`RespiratoryPhysiology`](@ref) are called `min_volume` and `max_volume`, also in C, Python, MATLAB and the JSON value of `--physiology`. |
| Any 1.x version | [`create_torso_phantom`](@ref) needs all sizes. The default was 128 for each of them. |
| Any 1.x version | Custom shapes: `idx_bounds` is replaced by [`idx_range`](@ref GeometricMedicalPhantoms.idx_range), which returns a range instead of its first and last index. The range is empty if the shape is outside the axis, so `for i in idx_range(ax, c, r)` needs no check for `-1`. |
| Any 1.x version | `count_voxels` and `calculate_volume` have the keyword `atol` instead of `tolerance`. |
| Any 1.x version | The volumes in `cardiac_volumes` are absolute. In 1.x the heart was scaled by the volume of a chamber divided by its mean over the signal, so a constant signal always gave the same heart, whatever its value. |
| Any 1.x version | The torso phantom accepts lung volumes from 1.2 to 6 L, and chamber volumes of 30-250 mL (ventricles) and 10-100 mL (atria). Other values, such as volumes in the wrong unit, are errors. |
| Any 1.x version | [`generate_respiratory_signal`](@ref) returns the same values for a time point whatever the duration is, and starts at the mid-range volume. In 1.x the signal was stretched to reach the minimum and maximum volume even if it was shorter than a breath. Now only the deepest breaths reach them. |
| Any 1.x version | The heart rate varies by the fraction `hr_var_amp`, 3 % by default. In 1.x the variation was smaller, 1.9 % with the default values. |
| Any 1.x version | [`draw!`](@ref) needs evenly spaced, increasing axes. It drew nothing with decreasing axes, and wrong shapes with unevenly spaced ones. Reverse the image after drawing to flip an axis. |
| Any 1.x version | `calculate_volume` returns a vector with the volume of every frame for a 4D phantom. It returned the sum over the frames. |
| Any 1.x version | The MATLAB function `signalLength` is gone. Use `numel` on the generated signal. |
| Any 1.x version | `--slice-position` of the command-line app is an error for volumes, where it had no effect. |
| 1.0.2 or older | `generate_cardiac_signals` varies the heart rate by 3 % by default. For a constant heart rate, pass `physiology = CardiacPhysiology(hr_var_amp = 0.0)`. |
| 1.0.1 or older | The keyword `fovs` of the `create_*_phantom` functions is now called `fov`. |
| 1.0.0 | The anatomy of the torso changed, including the position of the liver and the stomach, so all torso images differ. |

If your project has a `[compat]` entry for the package, set it to `GeometricMedicalPhantoms = "2"`.

## New in 2.0

### Position of the heart

In 1.x the left ventricle and the left atrium were on the same side of the body as the liver. In 2.0 the heart and the vessels are mirrored, so the left chambers are on the side of the stomach. The x axis points to the left side of the body, the y axis to the back, and the z axis to the head.

### Heart and lung volumes

In 1.x the walls of the heart chambers were scaled together with the blood, so the myocardium lost volume when the heart contracted. The tissue around the heart had a fixed size, set by the largest chamber volumes of the signal, and it covered a part of the lungs. The lung volume was therefore too small when the heart was beating.

In 2.0:

- the walls get thicker when a chamber contracts, so the myocardium nearly keeps its volume;
- the tissue around the heart grows and shrinks with the blood volume;
- the lung shapes compensate for the changing size of the heart, so the lung volume follows the respiratory signal and the chamber volumes follow the cardiac signals, independently of each other.

With a beating heart and normal breathing (2.4-3.0 L), the largest error of the lung volume is 1.4 % instead of 13.5 %, measured on a 128×128×128 grid. The errors of the chamber volumes remain below 5 %.

As a side effect, the diaphragm and the chest wall move slightly with the heartbeat. The equations are in the [Torso Phantom Technical Specification](phantoms/phantom_specification.md).

### MRI simulation with KomaMRI

- [`torso_spins`](@ref), [`shepp_logan_spins`](@ref) and [`tubes_spins`](@ref) create phantoms that consist of spins. The spins of the torso follow the respiratory and cardiac signals.
- [`koma_phantom`](@ref) assigns MR properties to the tissues and creates a KomaMRI `Phantom`. It is a package extension and needs `KomaMRI` or `KomaMRIBase`.
- The surplus blood of a contracted chamber waits outside the body, so the density of the blood spins stays constant.

See [MRI Simulation with KomaMRI](komamri.md) for a guide and the limitations.

### Custom shapes and phantoms

- The intensity types accept values of any number type, also mixed, such as `SheppLoganIntensities(skull = 1.0f0)`.
- [`draw!`](@ref) accepts a plain number as the intensity of every shape. Ellipsoids required an undocumented wrapper in 1.x, and cylinders could only replace voxels, not add to them.
- The constructors of the shapes accept coordinates of different types, such as `Ellipsoid(0, 0, 0, 0.5, 0.5, 0.5, 1.0)`.
- Rotating a `RotatedEllipsoid` repeatedly with `rotate_coronal` and `rotate_sagittal` gives the right orientation.
- The functions and types for [custom shapes and phantoms](@ref "Extending the Package") and for validation are public API.

### Command-line app and shared library

- The downloads are much smaller, because the code that the app and the library do not use is left out. The Linux version of the app shrinks from 284 MB to about 25 MB, and that of the library from 122 MB to about 25 MB.
- The app writes GIF files on Windows too. GIF files hold slices, so `--size` must have two elements; 3D sizes are an error for all phantoms.
- Static slices of the torso phantom can be written as PNG files.
- TIFF files of coronal and sagittal slices with motion have one page per time frame. The axes were mixed up in 1.x.
- The `--stack` option of the tubes phantom works. It failed with an error in 1.x.
- `geomphantoms signals respiratory` writes `.npy` files, which `--resp-signal` accepts.
- An invalid command line exits with code 2 instead of 1, the names of options cannot be shortened, and an option cannot be repeated. Errors and help are written to stderr. Without arguments, the app shows the help and exits with code 0.
- Masks are stored as 8-bit integers in NIfTI files instead of single bits, which few programs can read.
- NIfTI files contain the voxel size. It was always 1 mm in 1.x.
- NIfTI files of slices with motion have the size `(nx, ny, 1, nt)`, since the fourth dimension is the time in this format. It was `(nx, ny, nt)` in 1.x.
- The metadata contain the field of view also if it is the default, the plane of slices, and the values of `--intensity`, `--mask`, `--geometry`, `--stack`, `--resp-signal` and `--cardiac-signal`.
- No incomplete output file remains after an error.
- `--mask` works for the tubes phantom too. It was ignored in 1.x.
- An option that does not apply to the phantom, such as `--stack` for the torso phantom, is an error. It was ignored in 1.x. Only one of `--intensity`, `--mask` and `--stack` can be given.
- The Linux files need glibc 2.28 instead of 2.38, and the macOS files need macOS 11. This also applies to the shared library and the Python wheels.

### Language bindings

- C and Python: errors have a message. `gmp_last_error` returns it in C, and the exceptions contain it in Python.
- C, Python and MATLAB: masks of all phantoms. See the [C](bindings/c_cpp.md), [Python](bindings/python.md) and [MATLAB](bindings/matlab.md) pages.
- C and Python: several threads can render the frames of a torso phantom, see `gmp_set_num_threads` for [C](bindings/c_cpp.md) and `num_threads` for [Python](bindings/python.md). The default is one thread, and the number can change between calls. In Julia, the `max_threads` keyword of [`create_torso_phantom`](@ref) limits the number of threads.
- C: the parameter structs can be `NULL` to use the defaults, as documented, and passing only some of the four chamber volumes is an error. Both crashed in 1.x. Several frames without a signal, and an invalid duration or sampling frequency in `gmp_signal_length`, are errors too.
- C and Python: the library no longer blocks forever if it is started in one thread and used in another one. C programs have to call `gmp_init` first for this.
- Python: `SheppLoganIntensities.mri_default()` had wrong values for `extra_1` and `extra_2`. Signals of different lengths are an error instead of an out-of-bounds read. Python is started again with another `libstdc++` only if the library cannot be loaded without it, and not in interactive sessions.
- Python: the wheels for Linux and macOS find the Julia runtime, and all wheels install on every supported Python version. The wheels of 1.x failed to load on these systems and required Python 3.12.
- JavaScript: an experimental [WebAssembly module](bindings/javascript.md) for web pages and Node.js.
- MATLAB: the structs of intensities, geometry and physiology can contain only the fields to change. An unknown field, a size that is not a whole number, and a wrong path of the command-line app are errors. In 1.x they were ignored, rounded, and replaced by another copy of the app.

### Fixes

- Sagittal slices of the tubes phantom have the right orientation. The cylinders lay along the wrong axis in 1.x, so the slices did not match the volume.
- Torso phantoms with a respiratory or cardiac signal no longer fail on ARM processors, such as Apple Silicon, when Julia runs with several threads.
- A tubes phantom with a single tube contains the tube, in the center of the outer cylinder. The tube had no volume in 1.x, so it was missing.
- [`create_tubes_phantom`](@ref) returns `Bool` values for a vector of masks, as for a single mask, instead of numbers.
- Invalid arguments throw an `ArgumentError` that names the argument: numbers of voxels, field of view, slice position, motion signals, `duration`, `fs`, the respiratory and heart rates, the physiology parameters and the geometry of the tubes. The constructors of [`TubesGeometry`](@ref), [`CardiacPhysiology`](@ref), [`RespiratoryPhysiology`](@ref), [`SpinMotion`](@ref) and [`SpinPhantom`](@ref) check their arguments. Before, some of them gave empty images, `NaN` values or unrelated errors.
- [`draw!`](@ref) checks that the axes match the array. Axes of the wrong length could write outside the array.
- `fov` can be a vector as well as a tuple in all phantoms, and the numbers of voxels can be of any integer type.
- Arrays with indices that do not start at 1, such as `OffsetArray`s, work as signals, `fov`, `center` and `tube_fillings`, and in [`draw!`](@ref). Before, such a respiratory signal gave wrong images. [`SpinMotion`](@ref) and [`SpinPhantom`](@ref) reject them.
- The signal generators return all samples. Because of rounding, the last one was missing for some values, such as 1.2 s at 10 Hz.
- An unknown part of a mask, such as `TorsoMask(lungs = true)`, and an `eltype` that cannot hold the intensities are errors with a clear message.
- [`generate_respiratory_signal`](@ref) returns the mid-range lung volume with a `Vector` of time points for a single sample.
- Empty motion signals, and `supersample > 1` with a stack of masks or an integer element type, are rejected with a clear error.
- Drawing a cylinder that contains no grid point no longer fails with an assertion error.

## New in 1.1

- The `create_*_phantom` functions have a `supersample` keyword for [area sampling](@ref "Area Sampling").

## New in 1.0.1 to 1.0.3

### Julia package

- Improved anatomy of the torso phantom (1.0.1).
- Faster rendering (1.0.2).
- More parameters in [`CardiacPhysiology`](@ref), such as the exponents of the filling and emptying curves (1.0.3).

### Command-line app

- GIF output, except on Windows (1.0.1).
- The `--fov` option, and `--plane` for the orientation of TIFF frames (1.0.2).

### Language bindings

- Shared library for [C and C++](bindings/c_cpp.md), and wrappers for [Python](bindings/python.md) and [MATLAB](bindings/matlab.md) (1.0.3).
