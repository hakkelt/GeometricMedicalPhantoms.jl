using Documenter
using GeometricMedicalPhantoms
using KomaMRIBase
using Markdown: Markdown

# Run the examples of the README in one module, so that an example that no longer works stops the build.
readme = Markdown.parse_file(joinpath(@__DIR__, "..", "README.md"))
examples = [block.code for block in readme.content if block isa Markdown.Code && block.language == "julia"]
filter!(!contains("Pkg.add"), examples)
isempty(examples) && error("no examples found in the README")
mktempdir() do dir
    sandbox = Module(:ReadmeExamples)
    cd(() -> foreach(code -> Base.include_string(sandbox, code, "README.md"), examples), dir)
end

makedocs(
    sitename = "GeometricMedicalPhantoms.jl",
    format = Documenter.HTML(
        prettyurls = get(ENV, "CI", nothing) == "true",
        assets = [asset("assets/favicon.png", class = :ico, islocal = true)],
    ),
    pages = [
        "Home" => "index.md",
        "Phantoms" => [
            "Shepp-Logan Phantom" => "phantoms/shepp_logan.md",
            "Torso Phantom" => "phantoms/torso.md",
            "Torso Phantom Specification" => "phantoms/phantom_specification.md",
            "Tubes Phantom" => "phantoms/tubes.md",
        ],
        "MRI Simulation with KomaMRI" => "komamri.md",
        "Advanced" => [
            "Geometry Primitives" => "advanced/primitives.md",
            "Custom Phantoms" => "advanced/custom_phantoms.md",
        ],
        "Command-line Interface" => "cli.md",
        "Language Bindings" => [
            "C / C++" => "bindings/c_cpp.md",
            "Python" => "bindings/python.md",
            "MATLAB" => "bindings/matlab.md",
            "JavaScript" => "bindings/javascript.md",
        ],
        "API Reference" => "api.md",
        "Changes from 1.0 to 2.0" => "changes_v2.md",
    ],
    modules = [GeometricMedicalPhantoms],
    checkdocs = :public,
)

deploydocs(
    repo = "github.com/hakkelt/GeometricMedicalPhantoms.jl.git",
    push_preview = false,
)
