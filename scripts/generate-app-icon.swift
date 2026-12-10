import Foundation

// Run from the project root after replacing the 1024 px master in the Mac
// catalog. Safari has a separate identity and is intentionally left alone.
let catalog = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
    .appendingPathComponent("Support/Assets.xcassets")
let appIcon = catalog.appendingPathComponent("AppIcon.appiconset")
let mark = catalog.appendingPathComponent("SelectWrite.imageset")
let master = appIcon.appendingPathComponent("icon_512x512@2x.png")

func resize(to destination: URL, pixels: Int) throws {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/usr/bin/sips")
    process.arguments = ["-z", String(pixels), String(pixels), master.path, "--out", destination.path]
    process.standardOutput = FileHandle.nullDevice
    try process.run()
    process.waitUntilExit()
    guard process.terminationStatus == 0 else {
        throw CocoaError(.fileWriteUnknown, userInfo: [NSFilePathErrorKey: destination.path])
    }
}

for scale in [1, 2] {
    let suffix = scale == 1 ? ".png" : "@2x.png"
    for points in [16, 32, 128, 256, 512] {
        let file = appIcon.appendingPathComponent("icon_\(points)x\(points)\(suffix)")
        guard file != master else { continue }
        try resize(to: file, pixels: points * scale)
    }
    try resize(to: mark.appendingPathComponent("SelectWrite" + suffix), pixels: 64 * scale)
}

print("Updated the Mac app icons and SelectWrite header images.")
