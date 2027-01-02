using JuliaC

include("../lib/licenses/collect.jl")

@show ENV["JULIA_CPU_TARGET"]

cd(@__DIR__)

if isdir("build")
    rm("build"; recursive = true, force = true)
end

img = ImageRecipe(
    output_type = "--output-exe",
    file = "main.jl",
    # Leaves out unreachable code. Fails if a call cannot be resolved statically.
    trim_mode = "safe",
    add_ccallables = false,
    verbose = "CI" in keys(ENV) && ENV["CI"] == "true",
)

link = LinkRecipe(
    image_recipe = img,
    outname = "build/bin/geomphantoms",
    rpath = "@bundle",
    ld_flags = Sys.islinux() ? ["-Wl,--no-as-needed", "-lm"] : ["-lm"]
)

bun = BundleRecipe(
    link_recipe = link,
    output_dir = "build",
)

compile_products(img)
link_products(link)
bundle_products(bun)
collect_licenses("build")
