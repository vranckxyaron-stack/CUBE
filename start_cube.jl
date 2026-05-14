using Pkg
pakketten = ["GLMakie", "FileIO", "ImageIO", "Images","Observables", "Serialization", "GeometryBasics", "LinearAlgebra"]

println("Pakketten controleren...")
for pkg in pakketten
    if !haskey(Pkg.project().dependencies, pkg)
        println("  Installeren: $pkg ...")
        Pkg.add(pkg)
    else
        println("  OK: $pkg")
    end
end
println("")
println("Alle pakketten klaar!")
include("UI1.jl")