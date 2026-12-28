@compile_workload begin
    QUIET[] = true
    mktempdir() do dir
        path(name) = joinpath(dir, name)
        main(["info"])
        main(["signals", "respiratory", "--duration", "1.0", "--fs", "4.0", "--out", path("resp.csv")])
        main(["signals", "cardiac", "--duration", "1.0", "--fs", "4.0", "--out", path("cardiac.json")])
        main(["phantom", "shepp-logan", "--size", "16,16", "--out", path("a.npy")])
        main(["phantom", "shepp-logan", "--size", "16,16", "--out", path("a.png"), "--no-meta"])
        main(["phantom", "shepp-logan", "--size", "16,16", "--out", path("a.nii.gz"), "--no-meta"])
        main(["phantom", "torso", "--size", "16,16,16", "--out", path("a.mat"), "--no-meta"])
        main(["phantom", "torso", "--size", "16,16,16", "--out", path("a.tif"), "--no-meta"])
        main(["phantom", "torso", "--size", "16,16,16", "--format", "cfl", "--out", path("a"), "--no-meta"])
        main(
            [
                "phantom", "torso", "--size", "16,16", "--plane", "coronal", "--resp-signal", path("resp.csv"),
                "--cardiac-signal", path("cardiac.json"), "--out", path("a.gif"), "--no-meta",
            ]
        )
    end
    QUIET[] = false
end
