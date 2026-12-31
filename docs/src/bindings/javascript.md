# JavaScript

The phantoms and signals run in a web browser or in Node.js as a WebAssembly module. This interface is experimental.

The module needs 64-bit WebAssembly memory: Chrome or Edge from version 137, or Node.js 24. Safari does not support it, and Firefox is not tested. `isSupported()` returns whether the browser has this feature.

## Installation

Download `geomphantoms-wasm.tar.xz` from the [GitHub releases](https://github.com/hakkelt/GeometricMedicalPhantoms.jl/releases/latest) and extract it into a directory of your web page. The module is about 5 MB, or 1.4 MB if the server compresses it. The page has to be opened through a web server, because browsers do not load modules from files.

To build the module, follow `lib/javascript/README.md` in the repository.

## Quick start

```js
import { Phantoms } from './geomphantoms/src/index.js';

const phantoms = await Phantoms.load();
const [nx, ny] = [256, 256];
const { data } = phantoms.sheppLogan([nx, ny], { intensities: 'mri' });

// Show it on a canvas, with the y axis pointing up
const context = document.querySelector('canvas').getContext('2d');
const image = context.createImageData(nx, ny);
for (let y = 0; y < ny; y++)
  for (let x = 0; x < nx; x++) {
    const gray = 255 * data[x + nx * (ny - 1 - y)];
    image.data.set([gray, gray, gray, 255], 4 * (x + nx * y));
  }
context.putImageData(image, 0, 0);
```

A phantom is an object with `data` and `shape`. The first index changes fastest in `data`, so the voxel `(x, y, z)`, counted from 0, is `data[x + nx * (y + ny * z)]`.

The functions return when the phantom is finished, and the page does not react until then. Use a [Web Worker](https://developer.mozilla.org/en-US/docs/Web/API/Web_Workers_API) for large volumes.

## Phantoms

| Function | Options besides those below |
|----------|------------------------------|
| `sheppLogan(size, options)` | |
| `tubes(size, options)` | `geometry`: fields of [`TubesGeometry`](@ref) |
| `torso(size, options)` | `respiratorySignal`: lung volumes in liters; `cardiacVolumes`: `{ lv, rv, la, ra }` in mL |

`size` is `[nx, ny]` for a slice and `[nx, ny, nz]` for a volume. The options of all phantoms are:

- `plane`: `'axial'` (default), `'coronal'` or `'sagittal'`, for slices
- `slicePosition`: position of the slice in cm, 0 by default
- `intensities`: the intensities that differ from the defaults, with the names of the fields in Julia, such as `{ lung: 0.1 }`. For the Shepp-Logan phantom it can also be `'ct'` (default) or `'mri'`.
- `mask`: the parts to select, such as `{ lung: true }`. The result is a `Uint8Array` of zeros and ones.

```js
const tubes = phantoms.tubes([128, 128, 64], {
  geometry: { gap_fraction: 0.2 },
  intensities: { tube_fillings: [0.2, 0.4, 0.6, 0.8] }, // sets the number of tubes too
});
const lungs = phantoms.torso([128, 128], { plane: 'coronal', mask: { lung: true } });
```

The field of view is the default of the Julia functions.

## Motion

The signal generators take the parameters of the Julia functions, with the same defaults, and return typed arrays. With a signal, the last dimension of a torso phantom is the time:

```js
const { t, volume } = phantoms.respiratorySignal({ duration: 5, fs: 10, respiratoryRate: 15 });
const { volumes } = phantoms.cardiacSignals({ duration: 5, fs: 10, heartRate: 70, physiology: { lv_edv: 120 } });
const torso = phantoms.torso([128, 128], { plane: 'coronal', respiratorySignal: volume, cardiacVolumes: volumes });
// torso.shape is [128, 128, 50]
```

## Errors

Invalid arguments throw a `RangeError` with the message of the Julia package or the name of the wrong option.

## Combining with other Julia code

A program compiled with [Whisk.jl](https://github.com/SimonDanisch/Whisk.jl) can include the phantoms in its own module, which is smaller than two modules because Julia's runtime is there only once. Load `GeometricMedicalPhantomsLib` in the program, and add the `gmp_` functions, `malloc` and `free` to the exports, as `lib/wasm/build.jl` does. The constructor accepts the instantiated module:

```js
const phantoms = new Phantoms(await instantiate(wasm));
```
