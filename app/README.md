# GeometricMedicalPhantoms CLI

A command-line interface for generating medical imaging phantoms and physiological signals.

## Installation

### Option 1: Download Pre-built Binary (Recommended)

Download the latest release for your platform from the [Releases page](https://github.com/hakkelt/GeometricMedicalPhantoms.jl/releases):

- **Linux**: `geomphantoms-linux-x86_64.tar.xz` or `geomphantoms-linux-aarch64.tar.xz` (ARM)
- **macOS**: `geomphantoms-macos-aarch64.tar.xz` (Apple Silicon) or `geomphantoms-macos-x86_64.tar.xz` (Intel)
- **Windows**: `geomphantoms-windows-x86_64.zip`

Extract the archive and run the executable in its `bin` directory:

```bash
# Linux/macOS
./build/bin/geomphantoms info

# Windows
bin\geomphantoms.exe info
```

### Option 2: Build from Source

Requires Julia 1.12 and [JuliaC.jl](https://github.com/JuliaLang/JuliaC.jl).

```bash
julia -e 'using Pkg; Pkg.add(name="JuliaC", version="0.3.1")'
julia --project=./app -e 'using Pkg; Pkg.instantiate()'
JULIA_CPU_TARGET=native julia --project=./app app/build.jl
```

The executable will be in `app/build/bin/geomphantoms`.

### Option 3: Run with Julia

```bash
cd app
julia --project=. -e 'using GeometricMedicalPhantomsApp; GeometricMedicalPhantomsApp.main(ARGS)' -- info
```

## Usage

```bash
geomphantoms phantom shepp-logan --size 256,256 --plane axial --out shepp.npy
geomphantoms signals respiratory --duration 60 --rate 15 --out resp.csv
geomphantoms phantom torso --size 128,128 --plane coronal --resp-signal resp.csv --out torso.gif
```

`geomphantoms --help` lists the commands, and `geomphantoms phantom --help` and `geomphantoms signals --help` list
their options. The [documentation](https://hakkelt.github.io/GeometricMedicalPhantoms.jl/dev/cli/) describes the output
formats, the JSON specifications and the signal files.

## Development

Run the tests with `julia --project=app -e 'using Pkg; Pkg.test()'`. GitHub Actions runs them for every push and pull
request that changes the app, and builds the executables for every version tag.

## License

MIT License - see the parent package for details.
