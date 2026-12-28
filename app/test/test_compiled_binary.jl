# Tests a compiled executable. Run it in the test environment:
#   julia --project=test -e 'using Pkg; Pkg.develop([PackageSpec(path = "."), PackageSpec(path = "..")]); Pkg.instantiate()'
#   julia --project=test test/test_compiled_binary.jl build/bin/geomphantoms
using Test

include("cli_outputs.jl")

length(ARGS) == 1 || error("Usage: julia test_compiled_binary.jl <path-to-geomphantoms-executable>")

exe = abspath(ARGS[1])

@testset "compiled geomphantoms binary with $threads thread(s)" for threads in (1, 2)
    command(args) = ignorestatus(addenv(Cmd([exe; args]), "JULIA_NUM_THREADS" => threads))
    run_cli(args) = run(pipeline(command(args), stdout = devnull)).exitcode
    @test run_cli(["info"]) == 0
    CLIOutputs.test_outputs(run_cli)
end
