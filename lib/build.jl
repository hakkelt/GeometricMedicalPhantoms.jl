using JuliaC

include("licenses/collect.jl")

# Change working directory to the lib/ folder so that relative paths in
# ImageRecipe / LinkRecipe resolve correctly.
cd(@__DIR__)

if isdir("build")
    rm("build"; recursive = true, force = true)
end

# `--trim=safe` leaves out all code that is not reachable from the `@ccallable` functions, and the
# build fails if the compiler finds a call that it cannot resolve statically. All code reachable from
# these functions therefore has to be type-stable.
function do_build()
    # Not passed as `c_sources`, because JuliaC 0.3.1 cannot link more than one object file.
    threads_object = joinpath(mktempdir(), "threads.o")
    cflags = Base.shell_split(JuliaC.JuliaConfig.cflags(; framework = false))
    run(`$(JuliaC.get_compiler_cmd()) $cflags -O2 -Wall -c src/threads.c -o $threads_object`)

    img = ImageRecipe(
        output_type = "--output-lib",
        file = "src/GeometricMedicalPhantomsLib.jl",
        trim_mode = "safe",
        add_ccallables = true,
        verbose = false,
    )

    # Platform-specific library name (JuliaC appends the extension automatically)
    lib_name = Sys.iswindows() ? "geomphantoms" : "libgeomphantoms"
    link = LinkRecipe(
        image_recipe = img,
        outname = "build/lib/$(lib_name)",
        rpath = "@bundle",
        ld_flags = [threads_object, "-lm"],
    )

    bun = BundleRecipe(
        link_recipe = link,
        output_dir = "build",
    )

    compile_products(img)
    link_products(link)
    bundle_products(bun)
    collect_licenses("build")
    return
end

@info "Building shared library ..."
do_build()
@info "Build complete."
