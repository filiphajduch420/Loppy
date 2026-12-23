// swift-tools-version:6.2
import PackageDescription

let package = Package(
    name: "Loppy",
    platforms: [.macOS(.v26)],
    targets: [
        .target(name: "PetCore"),
        .target(name: "PetArt", dependencies: ["PetCore"]),
        .target(name: "PetPhoto", dependencies: ["PetCore"]),
        .target(name: "PetDesktop", dependencies: ["PetCore", "PetArt"]),
        .target(name: "PetUpdate"),
        .executableTarget(name: "Loppy", dependencies: ["PetCore", "PetArt", "PetPhoto", "PetDesktop", "PetUpdate"]),
        .testTarget(name: "PetCoreTests", dependencies: ["PetCore"]),
        .testTarget(name: "PetArtTests", dependencies: ["PetArt"]),
        .testTarget(name: "PetDesktopTests", dependencies: ["PetDesktop"]),
        .testTarget(name: "LoppyTests", dependencies: ["Loppy", "PetCore", "PetArt", "PetPhoto", "PetDesktop"]),
        .testTarget(name: "PetPhotoTests", dependencies: ["PetPhoto", "PetArt"]),
        .testTarget(name: "PetUpdateTests", dependencies: ["PetUpdate"]),
    ]
)
