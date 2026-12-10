import CoreGraphics
import CoreImage

/// Produces contrast/sharpness variants for a second OCR attempt.
///
/// The original image is always tried first. This helper is only used when
/// Vision returns no text, very little text, or a low-confidence result.
enum OCRImageEnhancer {
    static func enhanced(from image: CGImage, inverted: Bool = false) -> CGImage? {
        let width = CGFloat(image.width)
        let height = CGFloat(image.height)
        guard width > 0, height > 0 else { return nil }

        let longestSide = max(width, height)
        let scale: CGFloat
        if longestSide < 1_600 {
            scale = 2
        } else if longestSide < 2_400 {
            scale = 1.5
        } else {
            scale = 1
        }

        var output = CIImage(cgImage: image)
            .transformed(by: CGAffineTransform(scaleX: scale, y: scale))
            .applyingFilter(
                "CIColorControls",
                parameters: [
                    kCIInputSaturationKey: 0,
                    kCIInputContrastKey: 1.45,
                    kCIInputBrightnessKey: 0.02
                ]
            )
            .applyingFilter(
                "CISharpenLuminance",
                parameters: [kCIInputSharpnessKey: 0.65]
            )

        if inverted {
            output = output.applyingFilter("CIColorInvert")
        }

        let context = CIContext(options: [.cacheIntermediates: false])
        let bounds = output.extent.integral
        return context.createCGImage(output, from: bounds)
            ?? grayscaleFallback(from: image, size: bounds.size, inverted: inverted)
    }

    /// Core Image may fail to render on machines without a usable Metal device.
    /// Keep the second attempt to one 8-bit bitmap and a small contrast table.
    static func grayscaleFallback(from image: CGImage, size: CGSize, inverted: Bool) -> CGImage? {
        let byteLimit = 32 * 1_024 * 1_024
        guard let width = Int(exactly: size.width), let height = Int(exactly: size.height),
              width > 0, height > 0, width <= byteLimit else { return nil }
        let stride = (width + 15) & ~15
        guard height <= byteLimit / stride,
              let bitmap = CGContext(
                  data: nil, width: width, height: height, bitsPerComponent: 8,
                  bytesPerRow: stride, space: CGColorSpaceCreateDeviceGray(),
                  bitmapInfo: CGImageAlphaInfo.none.rawValue
              ), let data = bitmap.data else { return nil }

        let rect = CGRect(origin: .zero, size: size)
        bitmap.setFillColor(gray: 1, alpha: 1)
        bitmap.fill(rect)
        bitmap.interpolationQuality = .high
        bitmap.draw(image, in: rect)

        let table = (0...255).map { level -> UInt8 in
            let adjusted = (Double(level) - 127.5) * 1.45 + 127.5 + 0.02 * 255
            let value = UInt8(clamping: Int(adjusted.rounded()))
            return inverted ? 255 - value : value
        }
        let pixels = data.assumingMemoryBound(to: UInt8.self)
        for y in 0..<height {
            let row = pixels.advanced(by: y * stride)
            for x in 0..<width {
                row[x] = table[Int(row[x])]
            }
        }
        return bitmap.makeImage()
    }
}
