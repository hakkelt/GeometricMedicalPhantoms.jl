using GeometricMedicalPhantoms
using ExplicitImports
using KomaMRIBase: KomaMRIBase # loads the package extension, which is checked too
using Test

# Before Julia 1.11, names that are public but not exported cannot be recognized.
const CHECK_PUBLIC = VERSION >= v"1.11"

@testset "ExplicitImports" begin
    test_explicit_imports(
        GeometricMedicalPhantoms;
        # Internal names shared with the package extension
        all_explicit_imports_are_public = CHECK_PUBLIC &&
            (; ignore = (:AbstractTissueProperties, :tissue_list, :tissue_names)),
        # Base has no public function to register error hints
        all_qualified_accesses_are_public = CHECK_PUBLIC &&
            (; ignore = (:Experimental, :register_error_hint)),
    )
end
