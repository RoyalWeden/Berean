// Run from the repository root with swift scripts/native/app-icon/main.swift.
// Both systems apply their own masks. Icon Composer supplies the Mac background.
import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

let rgb = CGColorSpace(name: CGColorSpace.sRGB)!
func color(_ hex: Int, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(colorSpace: rgb, components: [CGFloat(hex >> 16)/255, CGFloat(hex >> 8 & 255)/255,
                                         CGFloat(hex & 255)/255, alpha])!
}

func render(_ pixels: Int, dark: Bool, layer: Bool, to url: URL) throws {
    let factor = CGFloat(pixels) / 1024
    let context = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0,
                            space: rgb, bitmapInfo: layer ? CGImageAlphaInfo.premultipliedLast.rawValue
                                                       : CGImageAlphaInfo.noneSkipLast.rawValue)!
    context.translateBy(x: 0, y: CGFloat(pixels))
    context.scaleBy(x: factor, y: -factor)
    func wash(_ path: CGPath, _ shades: [Int], _ a: CGPoint, _ b: CGPoint) {
        context.saveGState()
        context.addPath(path)
        context.clip()
        let gradient = CGGradient(colorsSpace: rgb, colors: shades.map { color($0) } as CFArray, locations: nil)!
        context.drawLinearGradient(gradient, start: a, end: b, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        context.restoreGState()
    }
    if !layer {
        let field = CGPath(rect: CGRect(x: 0, y: 0, width: 1024, height: 1024), transform: nil)
        let palette = dark ? [0x103C51, 0x0E2236, 0x081122, 0x050C19] : [0x219CA9, 0x13658A, 0x133C6B, 0x122848]
        wash(field, palette, .init(x: 120, y: 0), .init(x: 790, y: 1070))
    }
    // Page edges rise from the binding. The contrasting gutter separates the pages.
    for right in [false, true] {
        context.saveGState()
        if right { context.translateBy(x: 1024, y: 0); context.scaleBy(x: -1, y: 1) }
        let edge = CGMutablePath()
        edge.move(to: .init(x: 163, y: 326))
        edge.addQuadCurve(to: .init(x: 189, y: 304), control: .init(x: 163, y: 301))
        edge.addLine(to: .init(x: 462, y: 518))
        edge.addLine(to: .init(x: 488, y: 782))
        edge.addCurve(to: .init(x: 190, y: 722), control1: .init(x: 401, y: 736), control2: .init(x: 293, y: 717))
        edge.addQuadCurve(to: .init(x: 163, y: 695), control: .init(x: 163, y: 724))
        edge.closeSubpath()
        wash(edge, dark ? [0x47B9C8,0x237094] : [0xAFECEB,0x63B3CC], .init(x: 160, y: 370), .init(x: 410, y: 750))
        let leaf = CGMutablePath()
        let gutter: CGFloat = 498
        leaf.move(to: .init(x: 211, y: 265))
        leaf.addQuadCurve(to: .init(x: 239, y: 238), control: .init(x: 211, y: 236))
        leaf.addCurve(to: .init(x: gutter, y: 344), control1: .init(x: 342, y: 243), control2: .init(x: 431, y: 277))
        leaf.addLine(to: .init(x: gutter, y: 744))
        leaf.addCurve(to: .init(x: 237, y: 676), control1: .init(x: 416, y: 694), control2: .init(x: 332, y: 679))
        leaf.addQuadCurve(to: .init(x: 211, y: 649), control: .init(x: 211, y: 675))
        leaf.closeSubpath()
        wash(leaf, dark ? [0xCBEFF5,0x91D1ED,0x509CC2] : right ? [0xFFFFFF,0xF5FBFF,0xC3DEEC] : [0xFFFFFF,0xEBF6FA,0xB6D9E6],
             .init(x: 310, y: 330), .init(x: 525, y: 565))
        context.restoreGState()
    }
    let ribbon = CGMutablePath()
    ribbon.move(to: .init(x: 632, y: 263))
    ribbon.addQuadCurve(to: .init(x: 711, y: 244), control: .init(x: 671, y: 250))
    ribbon.addLine(to: .init(x: 711, y: 470))
    ribbon.addLine(to: .init(x: 672, y: 438))
    ribbon.addLine(to: .init(x: 632, y: 487))
    ribbon.closeSubpath()
    wash(ribbon, [0xE99039,0xFFBC53,0xFFD47A], .init(x: 660, y: 246), .init(x: 673, y: 479))
    let output = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(output, context.makeImage()!, nil)
    precondition(CGImageDestinationFinalize(output))
}

let phone = URL(fileURLWithPath: "apple/BereanIOS/Assets.xcassets/AppIcon.appiconset")
let mac = URL(fileURLWithPath: "apple/BereanMac/Berean.icon/Assets")
try FileManager.default.createDirectory(at: mac, withIntermediateDirectories: true)
for dark in [false,true] {
    let name = dark ? "Book-Dark.png" : "Book.png"
    try render(1024, dark: dark, layer: true, to: mac.appendingPathComponent(name))
    try render(1024, dark: dark, layer: false,
               to: phone.appendingPathComponent(dark ? "Berean-Dark.png" : "Berean-1024.png"))
}
