// Renders the PulseDeck app icon (1024², opaque) and launch logo (transparent).
// Usage: swift scripts/generate_assets.swift <Assets.xcassets path>
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

func rgb(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(
        srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
        green: CGFloat((hex >> 8) & 0xFF) / 255,
        blue: CGFloat(hex & 0xFF) / 255,
        alpha: alpha
    )
}

func makeContext(size: Int, opaque: Bool) -> CGContext {
    let info = opaque ? CGImageAlphaInfo.noneSkipLast.rawValue : CGImageAlphaInfo.premultipliedLast.rawValue
    return CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
                     space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: info)!
}

func save(_ context: CGContext, to path: String) {
    let url = URL(fileURLWithPath: path)
    let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(destination, context.makeImage()!, nil)
    CGImageDestinationFinalize(destination)
}

func drawMark(in ctx: CGContext, size: CGFloat) {
    let center = CGPoint(x: size / 2, y: size / 2)
    let ringRadius = size * 0.25
    let ringWidth = size * 0.038
    ctx.setLineWidth(ringWidth)

    ctx.setStrokeColor(rgb(0x00E5FF))
    ctx.setShadow(offset: .zero, blur: size * 0.04, color: rgb(0x00E5FF, 0.6))
    ctx.strokeEllipse(in: CGRect(x: center.x - size * 0.11 - ringRadius, y: center.y - ringRadius, width: ringRadius * 2, height: ringRadius * 2))

    ctx.setStrokeColor(rgb(0xFFB020))
    ctx.setShadow(offset: .zero, blur: size * 0.04, color: rgb(0xFFB020, 0.6))
    ctx.strokeEllipse(in: CGRect(x: center.x + size * 0.11 - ringRadius, y: center.y - ringRadius, width: ringRadius * 2, height: ringRadius * 2))

    let heights: [CGFloat] = [0.28, 0.5, 0.78, 1.0, 0.72, 0.46, 0.3]
    let barWidth = size * 0.04
    let gap = size * 0.034
    let total = CGFloat(heights.count) * barWidth + CGFloat(heights.count - 1) * gap
    var x = center.x - total / 2
    ctx.setShadow(offset: .zero, blur: size * 0.07, color: rgb(0xA855F7, 1))
    ctx.setFillColor(rgb(0xFFFFFF))
    for height in heights {
        let barHeight = size * 0.46 * height
        let rect = CGRect(x: x, y: center.y - barHeight / 2, width: barWidth, height: barHeight)
        ctx.addPath(CGPath(roundedRect: rect, cornerWidth: barWidth / 2, cornerHeight: barWidth / 2, transform: nil))
        ctx.fillPath()
        x += barWidth + gap
    }
    ctx.setShadow(offset: .zero, blur: 0, color: nil)
}

let assets = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "PulseDeck/Resources/Assets.xcassets"

// App icon
let iconSize = 1024
let icon = makeContext(size: iconSize, opaque: true)
let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB)!, colors: [rgb(0x1A2030), rgb(0x090B10)] as CFArray, locations: [0, 1])!
icon.drawLinearGradient(gradient, start: CGPoint(x: 0, y: CGFloat(iconSize)), end: CGPoint(x: 0, y: 0), options: [])
let glow = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB)!, colors: [rgb(0xA855F7, 0.38), rgb(0xA855F7, 0)] as CFArray, locations: [0, 1])!
icon.drawRadialGradient(glow, startCenter: CGPoint(x: 512, y: 512), startRadius: 0, endCenter: CGPoint(x: 512, y: 512), endRadius: 520, options: [])
drawMark(in: icon, size: CGFloat(iconSize))
save(icon, to: "\(assets)/AppIcon.appiconset/AppIcon-1024.png")

// Launch logo (transparent, 3x of 120pt)
let logoSize = 360
let logo = makeContext(size: logoSize, opaque: false)
drawMark(in: logo, size: CGFloat(logoSize))
save(logo, to: "\(assets)/LaunchLogo.imageset/LaunchLogo@3x.png")

print("Assets written to \(assets)")
