// Writes the Fortegra app icon, in-app logo and launch logo from one square 1024px image.
// Usage: swift scripts/generate_assets.swift <icon.png> [Assets.xcassets path]
// With no arguments it rebuilds the logos from the current app icon.
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

let arguments = CommandLine.arguments
let assets = arguments.count > 2 ? arguments[2] : "Fortegra/Resources/Assets.xcassets"
let iconPath = "\(assets)/AppIcon.appiconset/AppIcon-1024.png"
let sourcePath = arguments.count > 1 ? arguments[1] : iconPath

guard let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: sourcePath) as CFURL, nil),
      let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
    fatalError("Can't read \(sourcePath)")
}

func write(size: Int, cornerFraction: CGFloat, to path: String) {
    let opaque = cornerFraction == 0
    let info = opaque ? CGImageAlphaInfo.noneSkipLast.rawValue : CGImageAlphaInfo.premultipliedLast.rawValue
    let context = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: info)!
    let rect = CGRect(x: 0, y: 0, width: size, height: size)
    if !opaque {
        let radius = CGFloat(size) * cornerFraction
        context.addPath(CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil))
        context.clip()
    }
    context.interpolationQuality = .high
    context.draw(image, in: rect)
    let url = URL(fileURLWithPath: path) as CFURL
    let destination = CGImageDestinationCreateWithURL(url, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(destination, context.makeImage()!, nil)
    guard CGImageDestinationFinalize(destination) else { fatalError("Can't write \(path)") }
}

write(size: 1024, cornerFraction: 0, to: iconPath)                                    // opaque, as Apple requires
write(size: 512, cornerFraction: 0, to: "\(assets)/AppLogo.imageset/AppLogo.png")     // rounded in code
write(size: 348, cornerFraction: 0.225, to: "\(assets)/LaunchLogo.imageset/LaunchLogo@3x.png") // 116 pt
print("Assets written to \(assets)")
