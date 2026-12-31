# geometric-medical-phantoms for JavaScript

The phantoms and signals of [GeometricMedicalPhantoms.jl](https://github.com/hakkelt/GeometricMedicalPhantoms.jl),
compiled to WebAssembly. It is experimental and not published on npm.

```js
import { Phantoms } from './src/index.js';

const phantoms = await Phantoms.load();
const { data, shape } = phantoms.sheppLogan([256, 256]); // Float32Array in column-major order
```

The [documentation](https://hakkelt.github.io/GeometricMedicalPhantoms.jl/dev/bindings/javascript/) describes the
functions and the supported browsers.

## Build and test

On Linux x86-64 with Julia 1.13.4 or 1.13.5 and Node 24, from the root of the repository:

```sh
julia --project=lib/wasm -e 'using Pkg; Pkg.instantiate()'
julia --project=lib/wasm lib/wasm/build.jl                  # lib/javascript/dist
julia --project=lib/wasm lib/javascript/tests/reference.jl  # arrays to compare with
npm test --prefix lib/javascript
```
