# Licenses of the compiled files

GeometricMedicalPhantoms is available under the MIT license (`LICENSE`). The compiled downloads and the Python wheels also
contain the following software, each under its own license. The names refer to files in the directory `texts`.

| Files | Software | License | Text |
|---|---|---|---|
| `libjulia`, `libjulia-internal`, and parts of the phantom library and the app | [Julia](https://github.com/JuliaLang/julia) | MIT; other licenses for some parts | `Julia.md`, `Julia-THIRDPARTY.md`, `utf8proc.md`, `ryu.txt` |
| Parts of the phantom library and the app | Julia packages | see the directory `julia-packages` | |
| `libgmp`, `libgmpxx` | [GMP](https://gmplib.org) | LGPL-3.0-or-later or GPL-2.0-or-later | `LGPL-3.0.txt`, `GPL-3.0.txt` |
| `libmpfr` | [MPFR](https://www.mpfr.org) | LGPL-3.0-or-later | `LGPL-3.0.txt`, `GPL-3.0.txt` |
| `libatomic`, `libgcc_s`, `libgfortran`, `libgomp`, `libssp`, `libstdc++` | [GCC](https://gcc.gnu.org) runtime libraries | GPL-3.0-or-later with the GCC Runtime Library Exception | `GPL-3.0.txt`, `GCC-runtime-exception.txt` |
| `libquadmath` | [GCC](https://gcc.gnu.org) | LGPL-2.1-or-later | `LGPL-2.1.txt` |
| `libwinpthread` | [mingw-w64](https://www.mingw-w64.org) | MIT and BSD-3-Clause | `winpthreads.txt` |
| `libopenblas64_` | [OpenBLAS](https://github.com/OpenMathLib/OpenBLAS), with [LAPACK](https://github.com/Reference-LAPACK/lapack) | BSD-3-Clause | `OpenBLAS.txt`, `LAPACK.txt` |
| `libblastrampoline` | [libblastrampoline](https://github.com/JuliaLinearAlgebra/libblastrampoline) | MIT | `libblastrampoline.md` |
| `libdSFMT` | [dSFMT](https://github.com/MersenneTwister-Lab/dSFMT) | BSD-3-Clause | `dSFMT.txt` |
| `libopenlibm` | [OpenLibm](https://github.com/JuliaMath/openlibm) | MIT, ISC and BSD-2-Clause | `OpenLibm.md` |
| `libpcre2` | [PCRE2](https://github.com/PCRE2Project/pcre2) | BSD-3-Clause | `PCRE2.md` |
| `libunwind` on Linux | [libunwind](https://github.com/libunwind/libunwind) | MIT | `libunwind.txt` |
| `libunwind` on macOS | [LLVM libunwind](https://github.com/llvm/llvm-project) | Apache-2.0 with LLVM exception | `LLVM-libunwind.txt` |
| `libuv` | [libuv](https://github.com/JuliaLang/libuv) | MIT | `libuv.txt` |
| `libz` | [zlib](https://zlib.net) | Zlib | `zlib.txt` |
| `libzstd` | [Zstandard](https://github.com/facebook/zstd) | BSD-3-Clause | `Zstd.txt` |
| `cert.pem` | [Mozilla CA certificates](https://curl.se/docs/caextract.html) | MPL-2.0 | `MPL-2.0.txt` |

The libraries come from the official Julia release. They are separate files, so each can be replaced by another compatible
version.
