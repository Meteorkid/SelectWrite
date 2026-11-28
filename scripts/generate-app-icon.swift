import AppKit

struct IconSlot {
    let file: String
    let pixels: Int
}

let slots: [IconSlot] = [
    IconSlot(file: "icon_16x16.png", pixels: 16),
    IconSlot(file: "icon_16x16@2x.png", pixels: 32),
    IconSlot(file: "icon_32x32.png", pixels: 32),
    IconSlot(file: "icon_32x32@2x.png", pixels: 64),
    IconSlot(file: "icon_128x128.png", pixels: 128),
    IconSlot(file: "icon_128x128@2x.png", pixels: 256),
    IconSlot(file: "icon_256x256.png", pixels: 256),
    IconSlot(file: "icon_256x256@2x.png", pixels: 512),
    IconSlot(file: "icon_512x512.png", pixels: 512),
    IconSlot(file: "icon_512x512@2x.png", pixels: 1024)
]

func point(_ value: CGFloat, in size: CGFloat) -> CGFloat {
    value * size
}

func renderIcon(pixels: Int) -> Data {
    let canvas = CGFloat(pixels)
    let detailed = pixels >= 128
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: pixels,
        pixelsHigh: pixels,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    )!
    let context = NSGraphicsContext(bitmapImageRep: rep)!
    NSGraphicsContext.current = context
    NSColor.clear.setFill()
    NSRect(x: 0, y: 0, width: canvas, height: canvas).fill()

    let inset = point(0.0625, in: canvas)
    let rect = NSRect(
        x: inset,
        y: inset,
        width: canvas - inset * 2,
        height: canvas - inset * 2
    )
    let shape = NSBezierPath(
        roundedRect: rect,
        xRadius: point(0.185, in: canvas),
        yRadius: point(0.185, in: canvas)
    )

    if detailed {
        context.cgContext.saveGState()
        context.cgContext.setShadow(
            offset: CGSize(width: 0, height: -point(0.016, in: canvas)),
            blur: point(0.033, in: canvas),
            color: NSColor.black.withAlphaComponent(0.30).cgColor
        )
        context.cgContext.setFillColor(NSColor.black.cgColor)
        context.cgContext.addPath(shape.cgPath)
        context.cgContext.fillPath()
        context.cgContext.restoreGState()
    }

    let gradient = NSGradient(colors: [
        NSColor(calibratedRed: 0.35, green: 0.65, blue: 1.0, alpha: 1),
        NSColor(calibratedRed: 0.10, green: 0.36, blue: 0.92, alpha: 1)
    ])!
    gradient.draw(in: shape, angle: -55)

    if detailed {
        let glassRect = NSRect(
            x: inset + point(0.018, in: canvas),
            y: inset + point(0.46, in: canvas),
            width: canvas - (inset + point(0.018, in: canvas)) * 2,
            height: point(0.34, in: canvas)
        )
        let glass = NSBezierPath(
            roundedRect: glassRect,
            xRadius: point(0.16, in: canvas),
            yRadius: point(0.16, in: canvas)
        )
        NSGradient(colors: [
            NSColor.white.withAlphaComponent(0.30),
            NSColor.white.withAlphaComponent(0.03)
        ])!.draw(in: glass, angle: -90)

        shape.lineWidth = max(1, point(0.003, in: canvas))
        NSColor.white.withAlphaComponent(0.18).setStroke()
        shape.stroke()
    }

    let fontSize = point(0.44, in: canvas)
    let baseFont = NSFont.systemFont(ofSize: fontSize, weight: .semibold)
    let descriptor = baseFont.fontDescriptor.withDesign(.rounded) ?? baseFont.fontDescriptor
    let font = NSFont(descriptor: descriptor, size: fontSize) ?? baseFont
    let paragraph = NSMutableParagraphStyle()
    paragraph.alignment = .center
    let attributes: [NSAttributedString.Key: Any] = [
        .font: font,
        .foregroundColor: NSColor.white,
        .paragraphStyle: paragraph
    ]
    let text = "译" as NSString
    let textSize = text.size(withAttributes: attributes)
    text.draw(
        at: NSPoint(
            x: (canvas - textSize.width) / 2,
            y: (canvas - textSize.height) / 2 - point(0.008, in: canvas)
        ),
        withAttributes: attributes
    )

    context.flushGraphics()
    NSGraphicsContext.current = nil
    return rep.representation(using: .png, properties: [:])!
}

let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let assetSets = [
    root.appendingPathComponent("Support/Assets.xcassets/AppIcon.appiconset"),
    root.appendingPathComponent("browser-extension/safari-project/SelectionTranslator Safari/SelectionTranslator Safari/Assets.xcassets/AppIcon.appiconset")
]

for set in assetSets {
    try FileManager.default.createDirectory(at: set, withIntermediateDirectories: true)
    for slot in slots {
        let data = renderIcon(pixels: slot.pixels)
        try data.write(to: set.appendingPathComponent(slot.file))
    }
    let contents = """
    {
      "images" : [
        { "filename" : "icon_16x16.png", "idiom" : "mac", "scale" : "1x", "size" : "16x16" },
        { "filename" : "icon_16x16@2x.png", "idiom" : "mac", "scale" : "2x", "size" : "16x16" },
        { "filename" : "icon_32x32.png", "idiom" : "mac", "scale" : "1x", "size" : "32x32" },
        { "filename" : "icon_32x32@2x.png", "idiom" : "mac", "scale" : "2x", "size" : "32x32" },
        { "filename" : "icon_128x128.png", "idiom" : "mac", "scale" : "1x", "size" : "128x128" },
        { "filename" : "icon_128x128@2x.png", "idiom" : "mac", "scale" : "2x", "size" : "128x128" },
        { "filename" : "icon_256x256.png", "idiom" : "mac", "scale" : "1x", "size" : "256x256" },
        { "filename" : "icon_256x256@2x.png", "idiom" : "mac", "scale" : "2x", "size" : "256x256" },
        { "filename" : "icon_512x512.png", "idiom" : "mac", "scale" : "1x", "size" : "512x512" },
        { "filename" : "icon_512x512@2x.png", "idiom" : "mac", "scale" : "2x", "size" : "512x512" }
      ],
      "info" : { "author" : "xcode", "version" : 1 }
    }

    """
    try contents.write(to: set.appendingPathComponent("Contents.json"), atomically: true, encoding: .utf8)
}

// The catalog itself needs a Contents.json as well.
for catalog in [
    root.appendingPathComponent("Support/Assets.xcassets"),
    root.appendingPathComponent("browser-extension/safari-project/SelectionTranslator Safari/SelectionTranslator Safari/Assets.xcassets")
] {
    let contents = """
    {
      "info" : { "author" : "xcode", "version" : 1 }
    }

    """
    try contents.write(to: catalog.appendingPathComponent("Contents.json"), atomically: true, encoding: .utf8)
}

print("Generated \(slots.count) icon sizes in \(assetSets.count) asset catalogs")
