import AppKit

extension NSImage {
    /// Average color of the image, used to tint the equalizer.
    var averageColor: NSColor? {
        guard let tiff = tiffRepresentation, let bitmap = NSBitmapImageRep(data: tiff),
              let small = bitmap.cgImage.flatMap({ image -> NSBitmapImageRep? in
                  let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 1, pixelsHigh: 1, bitsPerSample: 8,
                                             samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                             colorSpaceName: .deviceRGB, bytesPerRow: 4, bitsPerPixel: 32)
                  guard let rep, let context = NSGraphicsContext(bitmapImageRep: rep) else { return nil }
                  context.cgContext.interpolationQuality = .medium
                  context.cgContext.draw(image, in: CGRect(x: 0, y: 0, width: 1, height: 1))
                  return rep
              }),
              let color = small.colorAt(x: 0, y: 0) else { return nil }
        // Lighten dark covers so the bars stay visible
        let brightness = max(color.brightnessComponent, 0.55)
        return NSColor(hue: color.hueComponent, saturation: min(color.saturationComponent, 0.8),
                       brightness: brightness, alpha: 1)
    }
}
