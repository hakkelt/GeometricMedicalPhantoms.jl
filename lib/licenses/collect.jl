using Pkg

# The start of the name of each library whose license is in the directory `texts`
const LICENSED_LIBRARIES = [
    "julia", "gmp", "gmpxx", "mpfr", "atomic", "gcc_s", "gfortran", "gomp", "ssp", "stdc++", "quadmath", "winpthread",
    "gcc_s_seh", "openblas64_", "blastrampoline", "dSFMT", "openlibm", "pcre2", "unwind", "uv", "z", "zstd", "geomphantoms",
]

"""
    collect_licenses(build)

Write the licenses of all software in the directory `build` to its subdirectory `licenses`. Throw an error if `build`
contains a library without a known license.
"""
function collect_licenses(build)
    for (_, _, files) in walkdir(build), file in files
        contains(file, r"\.(so|dylib|dll)(\.|$)") || continue
        name = chopprefix(file, "lib")
        any(library -> startswith(name, library * "-") || startswith(name, library * "."), LICENSED_LIBRARIES) ||
            error("The license of $file is unknown. Add it to lib/licenses.")
    end

    dest = mkpath(joinpath(build, "licenses"))
    cp(joinpath(@__DIR__, "texts"), joinpath(dest, "texts"))
    copy_text(joinpath(@__DIR__, "..", "..", "LICENSE"), joinpath(dest, "LICENSE"))
    julia = "https://github.com/JuliaLang/julia/releases/download/v$VERSION/julia-$VERSION-full.tar.gz"
    write(
        joinpath(dest, "README.md"),
        read(joinpath(@__DIR__, "README.md"), String),
        """

        These files were built with Julia $VERSION. Its [source code]($julia) includes that of the libraries, except for GCC and
        mingw-w64. [Yggdrasil](https://github.com/JuliaPackaging/Yggdrasil) has the build scripts for all of them.
        """
    )
    collect_package_licenses(joinpath(dest, "julia-packages"), values(Pkg.project().dependencies))
    return
end

"""
    collect_package_licenses(dest, uuids)

Copy the licenses of the Julia packages `uuids` and of all their dependencies to `dest`. The packages that are part of Julia
are left out.
"""
function collect_package_licenses(dest, uuids)
    mkpath(dest)
    dependencies = Pkg.dependencies()
    queue, seen = collect(uuids), Set(uuids)
    while !isempty(queue)
        package = dependencies[pop!(queue)]
        new = setdiff(values(package.dependencies), seen)
        union!(seen, new)
        append!(queue, new)
        (package.source === nothing || startswith(package.source, Sys.STDLIB)) && continue
        files = filter(contains(r"^(licen[sc]e|copying|notice)"i), readdir(package.source))
        isempty(files) && error("The package $(package.name) has no license file")
        for file in files
            copy_text(joinpath(package.source, file), joinpath(dest, "$(package.name)-$file"))
        end
    end
    return
end

# Not `cp`, since the files of installed packages are read-only.
copy_text(source, dest) = write(dest, read(source))
