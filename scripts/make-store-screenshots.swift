// Designs the App Store images for every locale in captions.json from the raw captures:
// a colour scene per shot, a tilted phone, one enlarged piece of the real UI and a big headline.
//
//   swift scripts/make-store-screenshots.swift docs/app-store/raw docs/app-store/captions.json asc/screenshots [WxH]
//
// WxH defaults to 1206x2622. The scene is drawn once per shot, then each locale only adds its headline.
// Coordinates are in 1206x2622 design points with y pointing down. Writes opaque RGB PNGs.
import AppKit
import CoreText
import Foundation
import ImageIO
import UniformTypeIdentifiers

func fail(_ message: String) -> Never {
    FileHandle.standardError.write((message + "\n").data(using: .utf8)!)
    exit(1)
}

let args = CommandLine.arguments
guard args.count == 4 || args.count == 5 else { fail("usage: make-store-screenshots.swift <raw-dir> <captions.json> <out-dir> [WxH]") }
let size = (args.count == 5 ? args[4] : "1206x2622").split(separator: "x").compactMap { Int($0) }
guard size.count == 2 else { fail("size must look like 1206x2622") }
let W = size[0], H = size[1]
let DW: CGFloat = 1206, DH: CGFloat = 2622
let space = CGColorSpace(name: CGColorSpace.sRGB)!

func rgb(_ hex: Int, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: alpha)
}

// MARK: - Scenes

enum Decor { case rays, records, wave, rings }

/// An enlarged piece of the capture: `crop` in raw pixels, centred at `at`, drawn `width` wide.
struct Pop { let crop: CGRect; let at: CGPoint; let width: CGFloat; let tilt: CGFloat; let radius: CGFloat }

struct Scene {
    let top, bottom, line1, line2, glow: Int
    let decor: Decor
    let phoneWidth: CGFloat, phoneTop: CGFloat, tilt: CGFloat
    let pops: [Pop]
}

let scenes: [String: Scene] = [
    "decks": Scene(top: 0xE3262C, bottom: 0x5A0509, line1: 0xFFF3D1, line2: 0xFFC928, glow: 0xFF7A1A, decor: .rays,
                   phoneWidth: 930, phoneTop: 600, tilt: -6,
                   pops: [Pop(crop: CGRect(x: 49, y: 1982, width: 1108, height: 354), at: CGPoint(x: 603, y: 2330), width: 1120, tilt: 3, radius: 60)]),
    "explore": Scene(top: 0xFFD84A, bottom: 0xF08A00, line1: 0x241400, line2: 0xB3121A, glow: 0xFFF3D1, decor: .records,
                     phoneWidth: 930, phoneTop: 600, tilt: 0,
                     pops: [Pop(crop: CGRect(x: 30, y: 1372, width: 1146, height: 222), at: CGPoint(x: 603, y: 1765), width: 1140, tilt: -3, radius: 50)]),
    "cues": Scene(top: 0x12633A, bottom: 0x04170D, line1: 0xFFF3D1, line2: 0x3DDC84, glow: 0x3DDC84, decor: .wave,
                  phoneWidth: 930, phoneTop: 600, tilt: 5,
                  pops: [Pop(crop: CGRect(x: 49, y: 1663, width: 1108, height: 639), at: CGPoint(x: 603, y: 2160), width: 1130, tilt: -2.5, radius: 60)]),
    "fx": Scene(top: 0xFF8A2A, bottom: 0x8A1F00, line1: 0xFFF3D1, line2: 0x2A0E00, glow: 0xFFE88A, decor: .rings,
                phoneWidth: 930, phoneTop: 600, tilt: -5,
                pops: [Pop(crop: CGRect(x: 49, y: 1658, width: 1108, height: 644), at: CGPoint(x: 603, y: 2160), width: 1130, tilt: 2.5, radius: 60)]),
    "folders": Scene(top: 0xD71920, bottom: 0xFF7A1A, line1: 0xFFF3D1, line2: 0xFFE88A, glow: 0xFFC928, decor: .records,
                     phoneWidth: 930, phoneTop: 600, tilt: 0,
                     pops: [Pop(crop: CGRect(x: 49, y: 711, width: 536, height: 470), at: CGPoint(x: 290, y: 1390), width: 540, tilt: -8, radius: 56),
                            Pop(crop: CGRect(x: 621, y: 1217, width: 536, height: 470), at: CGPoint(x: 900, y: 1770), width: 540, tilt: 7, radius: 56)]),
    "guide": Scene(top: 0x3A2208, bottom: 0x0E0A07, line1: 0xFFF3D1, line2: 0xFFC928, glow: 0xFFC928, decor: .rays,
                   phoneWidth: 930, phoneTop: 600, tilt: 5,
                   pops: [Pop(crop: CGRect(x: 67, y: 2339, width: 1072, height: 171), at: CGPoint(x: 603, y: 2475), width: 1110, tilt: 5, radius: 60)]),
]

// MARK: - Drawing helpers

func context() -> CGContext {
    guard let ctx = CGContext(data: nil, width: W, height: H, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                              bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { fail("could not create a bitmap") }
    ctx.interpolationQuality = .high
    return ctx
}

/// Switches to design points with y pointing down.
func useDesignSpace(_ ctx: CGContext) {
    ctx.translateBy(x: 0, y: CGFloat(H))
    ctx.scaleBy(x: CGFloat(W) / DW, y: -CGFloat(H) / DH)
}

func rounded(_ rect: CGRect, _ radius: CGFloat) -> CGPath {
    CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
}

func drawImage(_ image: CGImage, in rect: CGRect, radius: CGFloat, _ ctx: CGContext) {
    ctx.saveGState()
    ctx.addPath(rounded(rect, radius))
    ctx.clip()
    ctx.translateBy(x: rect.minX, y: rect.maxY)
    ctx.scaleBy(x: 1, y: -1)
    ctx.draw(image, in: CGRect(origin: .zero, size: rect.size))
    ctx.restoreGState()
}

func glow(_ color: Int, at center: CGPoint, radius: CGFloat, alpha: CGFloat, _ ctx: CGContext) {
    let gradient = CGGradient(colorsSpace: space, colors: [rgb(color, alpha), rgb(color, 0)] as CFArray, locations: [0, 1])!
    ctx.drawRadialGradient(gradient, startCenter: center, startRadius: 0, endCenter: center, endRadius: radius, options: [])
}

func rotated(_ degrees: CGFloat, around p: CGPoint, _ ctx: CGContext, _ body: () -> Void) {
    ctx.saveGState()
    ctx.translateBy(x: p.x, y: p.y)
    ctx.rotate(by: degrees * .pi / 180)
    ctx.translateBy(x: -p.x, y: -p.y)
    body()
    ctx.restoreGState()
}

func drawRecord(at c: CGPoint, radius r: CGFloat, label: Int, _ ctx: CGContext) {
    func disc(_ radius: CGFloat) -> CGRect { CGRect(x: c.x - radius, y: c.y - radius, width: radius * 2, height: radius * 2) }
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -18), blur: 50, color: rgb(0, 0.45))
    ctx.setFillColor(rgb(0x120C08))
    ctx.fillEllipse(in: disc(r))
    ctx.restoreGState()
    ctx.setLineWidth(2)
    ctx.setStrokeColor(rgb(0xFFF3D1, 0.13))
    for k in stride(from: r * 0.42, to: r * 0.97, by: 11) { ctx.strokeEllipse(in: disc(k)) }
    ctx.setFillColor(rgb(label))
    ctx.fillEllipse(in: disc(r * 0.34))
    ctx.setFillColor(rgb(0x120C08))
    ctx.fillEllipse(in: disc(r * 0.045))
}

func drawDecor(_ scene: Scene, _ ctx: CGContext) {
    let c = CGPoint(x: DW / 2, y: 1500)
    switch scene.decor {
    case .rays:
        ctx.setFillColor(rgb(scene.glow, 0.17))
        for i in 0..<18 {
            let a = CGFloat(i) * .pi / 9
            ctx.move(to: c)
            ctx.addLine(to: CGPoint(x: c.x + cos(a) * 2600, y: c.y + sin(a) * 2600))
            ctx.addLine(to: CGPoint(x: c.x + cos(a + .pi / 18) * 2600, y: c.y + sin(a + .pi / 18) * 2600))
            ctx.fillPath()
        }
    case .rings:
        ctx.setStrokeColor(rgb(scene.glow, 0.28))
        for i in 1...12 {
            let r = CGFloat(i) * 150
            ctx.setLineWidth(CGFloat(26 - i * 2 > 4 ? 26 - i * 2 : 4))
            ctx.strokeEllipse(in: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2))
        }
    case .wave:
        ctx.setFillColor(rgb(scene.glow, 0.32))
        for i in 0..<42 {
            let t = CGFloat(i)
            let h = 160 + 620 * abs(sin(t * 0.55) * cos(t * 0.21 + 0.6))
            ctx.addPath(rounded(CGRect(x: t * 29 + 3, y: 1180 - h / 2, width: 17, height: h), 8.5))
        }
        ctx.fillPath()
    case .records:
        drawRecord(at: CGPoint(x: 1170, y: 930), radius: 330, label: scene.line2, ctx)
        drawRecord(at: CGPoint(x: 60, y: 2330), radius: 390, label: scene.glow, ctx)
    }
}

/// Everything except the headline.
func base(_ scene: Scene, raw: CGImage) -> CGImage {
    let ctx = context()
    useDesignSpace(ctx)
    let ground = CGGradient(colorsSpace: space, colors: [rgb(scene.top), rgb(scene.bottom)] as CFArray, locations: [0, 1])!
    ctx.drawLinearGradient(ground, start: .zero, end: CGPoint(x: 0, y: DH), options: [])
    drawDecor(scene, ctx)
    glow(scene.glow, at: CGPoint(x: DW / 2, y: 1450), radius: 1050, alpha: 0.5, ctx)

    let w = scene.phoneWidth, h = w * CGFloat(raw.height) / CGFloat(raw.width)
    let screen = CGRect(x: (DW - w) / 2, y: scene.phoneTop, width: w, height: h)
    rotated(scene.tilt, around: CGPoint(x: screen.midX, y: screen.midY), ctx) {
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: -40), blur: 110, color: rgb(0, 0.65))
        ctx.setFillColor(rgb(0x8C7A5C))
        ctx.addPath(rounded(screen.insetBy(dx: -26, dy: -26), 148))
        ctx.fillPath()
        ctx.restoreGState()
        ctx.setFillColor(rgb(0x060403))
        ctx.addPath(rounded(screen.insetBy(dx: -20, dy: -20), 142))
        ctx.fillPath()
        drawImage(raw, in: screen, radius: 122, ctx)
    }

    for pop in scene.pops {
        guard let piece = raw.cropping(to: pop.crop) else { fail("bad crop \(pop.crop)") }
        let height = pop.width * pop.crop.height / pop.crop.width
        let rect = CGRect(x: pop.at.x - pop.width / 2, y: pop.at.y - height / 2, width: pop.width, height: height)
        rotated(pop.tilt, around: pop.at, ctx) {
            ctx.saveGState()
            ctx.setShadow(offset: CGSize(width: 0, height: -30), blur: 80, color: rgb(0, 0.7))
            ctx.setFillColor(rgb(0x24170D))
            ctx.addPath(rounded(rect, pop.radius))
            ctx.fillPath()
            ctx.restoreGState()
            drawImage(piece, in: rect, radius: pop.radius, ctx)
            ctx.setStrokeColor(rgb(0xFFE88A))
            ctx.setLineWidth(6)
            ctx.addPath(rounded(rect, pop.radius))
            ctx.strokePath()
        }
    }
    return ctx.makeImage()!
}

// MARK: - Headline

/// Heavy system font tagged with the locale, so the cascade picks the right CJK, Thai, Arabic or Hebrew face.
func line(_ text: String, size: CGFloat, color: Int, locale: String) -> CTLine {
    CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: [
        .font: NSFont.systemFont(ofSize: size, weight: .black),
        .foregroundColor: NSColor(cgColor: rgb(color))!,
        NSAttributedString.Key(kCTLanguageAttributeName as String): locale,
    ]))
}

func width(_ line: CTLine) -> CGFloat { CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil)) }

func drawHeadline(_ caption: String, scene: Scene, locale: String, _ ctx: CGContext) {
    let parts = caption.components(separatedBy: "\n")
    guard parts.count == 2 else { fail("\(locale): a caption needs two lines: \(caption)") }
    var size: CGFloat = locale.hasPrefix("ar") ? 122 : 148 // Arabic descenders and marks need more room
    func set() -> [CTLine] { [line(parts[0], size: size, color: scene.line1, locale: locale), line(parts[1], size: size, color: scene.line2, locale: locale)] }
    var lines = set()
    while lines.contains(where: { width($0) > 1086 }) {
        size -= 2
        if size < 76 { fail("\(locale): caption too long: \(caption)") }
        lines = set()
    }
    let step = size * 1.18, middle: CGFloat = 330
    for (i, l) in lines.enumerated() {
        ctx.textMatrix = CGAffineTransform(scaleX: 1, y: -1)
        ctx.textPosition = CGPoint(x: (DW - width(l)) / 2, y: middle + (CGFloat(i) - 0.5) * step + size * 0.35)
        CTLineDraw(l, ctx)
    }
}

// MARK: - Run

struct Captions: Decodable { let shots: [String]; let locales: [String: [String]] }

let rawDir = URL(fileURLWithPath: args[1]), outDir = URL(fileURLWithPath: args[3])
guard let data = FileManager.default.contents(atPath: args[2]),
      let captions = try? JSONDecoder().decode(Captions.self, from: data) else { fail("could not read \(args[2])") }

var bases: [CGImage] = []
for shot in captions.shots {
    guard let scene = scenes[shot] else { fail("no scene for \(shot)") }
    let url = rawDir.appendingPathComponent(shot + ".png")
    guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
          let raw = CGImageSourceCreateImageAtIndex(source, 0, nil) else { fail("missing raw screenshot \(url.path)") }
    bases.append(base(scene, raw: raw))
}

try? FileManager.default.removeItem(at: outDir)
for (locale, texts) in captions.locales.sorted(by: { $0.key < $1.key }) {
    guard texts.count == captions.shots.count else { fail("\(locale): \(texts.count) captions for \(captions.shots.count) shots") }
    let dir = outDir.appendingPathComponent(locale)
    try! FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    for (i, shot) in captions.shots.enumerated() {
        let ctx = context()
        ctx.draw(bases[i], in: CGRect(x: 0, y: 0, width: W, height: H))
        useDesignSpace(ctx)
        drawHeadline(texts[i], scene: scenes[shot]!, locale: locale, ctx)
        let url = dir.appendingPathComponent(String(format: "%02d-%@.png", i + 1, shot))
        guard let image = ctx.makeImage(),
              let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else { fail("could not write \(url.path)") }
        CGImageDestinationAddImage(dest, image, nil)
        if !CGImageDestinationFinalize(dest) { fail("could not write \(url.path)") }
    }
}
print("wrote \(captions.locales.count) locales × \(captions.shots.count) screenshots to \(outDir.path)")
