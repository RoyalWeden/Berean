"""Exercise the production note image cache in isolation on Mac or an explicit QA simulator."""
import argparse
import base64
import pathlib
import struct
import subprocess
import tempfile
import uuid
import zlib


def png(width, height, color, level=0):
    def chunk(kind, data):
        return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))

    # A strip outside the old three samples changes visible pixels. Stored
    # DEFLATE blocks keep lengths identical and a trailing comment keeps the
    # differing checksums away from the tail sample.
    header = struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0)
    rows = b"".join(b"\0" + (color if 8 <= y < 16 else b"\0\0\0") * width for y in range(height))
    return (b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", header) + chunk(b"IDAT", zlib.compress(rows, level))
            + chunk(b"tEXt", b"Comment\0" + b"." * 120) + chunk(b"IEND", b""))


def image_uri(color):
    return "data:image/png;base64," + base64.b64encode(png(96, 64, color)).decode("ascii")


red, blue = image_uri(b"\xff\0\0"), image_uri(b"\0\0\xff")
assert red != blue and len(red) == len(blue)
for offset in (0, len(red) // 2, len(red) - 48):
    assert red[offset:offset + 48] == blue[offset:offset + 48]


root = pathlib.Path(__file__).resolve().parents[3]
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--simulator", type=uuid.UUID, help="Booted, isolated iOS simulator UDID")
simulator = parser.parse_args().simulator
source = (root / "apple/Shared/NoteTableLayout.swift").read_text()
start = source.index("    nonisolated(unsafe) private static let imageCache")
end = source.index("    /// Posted on the main thread", start)
decoder = source[source.index("    static func decodedImage("):source.index("    /// Inline `data:` images")]
images = (root / "Packages/BereanKit/Sources/BereanNotes/NoteImages.swift").read_text()
views = (root / "apple/Shared/NotesViews.swift").read_text()
preview_start = views.index("private actor NotePreviewImageDecoder")
preview = views[preview_start:views.index("\n}", preview_start) + 2]
probe = """
import ImageIO
#if os(macOS)
import AppKit
typealias PlatformImage = NSImage
#else
import UIKit
typealias PlatformImage = UIImage
#endif

""" + images + """
enum Probe {
""" + source[start:end] + """
""" + decoder + """
    // The stub deliberately has no network access.
    static func remoteImage(_ source: String) -> PlatformImage? { nil }

    static func hasRedStrip(_ image: PlatformImage) -> Bool {
        #if os(macOS)
        let pixels = image.cgImage(forProposedRect: nil, context: nil, hints: nil)!
        #else
        let pixels = image.cgImage!
        #endif
        let context = CGContext(data: nil, width: 96, height: 64, bitsPerComponent: 8,
            bytesPerRow: 96 * 4, space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue)!
        context.draw(pixels, in: CGRect(x: 0, y: 0, width: 96, height: 64))
        let bytes = context.data!.assumingMemoryBound(to: UInt8.self)
        var red = 0, blue = 0
        for i in stride(from: 0, to: 96 * 64 * 4, by: 4) {
            red += Int(bytes[i])
            blue += Int(bytes[i + 2])
        }
        precondition(max(red, blue) > 100_000, "Missing test strip")
        return red > blue
    }

    static func verifyInlineImages() {
        let red = "RED_IMAGE_DATA"
        let blue = "BLUE_IMAGE_DATA"
        for (source, expectedRed) in [(red, true), (blue, false), (red, true), (blue, false)] {
            guard let image = decodedImage(source), hasRedStrip(image) == expectedRed else {
                print("Wrong pixels returned for equal-length images with identical samples")
                exit(1)
            }
        }
        releaseCachedImages()
        precondition(!hasRedStrip(decodedImage(blue)!))
        precondition(hasRedStrip(decodedImage(red)!))
        releaseCachedImages()
        let budget = imageCache.totalCostLimit
        defer { imageCache.totalCostLimit = budget }
        // Fits the pixels and key alone, but not the encoded PNG bytes as well.
        imageCache.totalCostLimit = 96 * 64 * 4 + (red as NSString).length * 2
        precondition(hasRedStrip(decodedImage(red)!))
        precondition(imageCache.object(forKey: red as NSString) == nil, "Over-budget source was cached")
        print("Exact pixel identity, purge and oversized URI bypass passed")
    }

    static func count() -> Int {
        (0..<48).filter { imageCache.object(forKey: String($0) as NSString) != nil }.count
    }

    static func run() {
        for n in 0..<48 {
            autoreleasepool {
                #if os(macOS)
                let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 1024, pixelsHigh: 1024,
                    bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                    colorSpaceName: .deviceRGB, bytesPerRow: 4096, bitsPerPixel: 32)!
                memset(bitmap.bitmapData!, Int32(n + 1), 4194304)
                let image = NSImage(size: NSSize(width: 1024, height: 1024))
                image.addRepresentation(bitmap)
                #else
                let context = CGContext(data: nil, width: 1024, height: 1024, bitsPerComponent: 8,
                    bytesPerRow: 4096, space: CGColorSpaceCreateDeviceRGB(),
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
                memset(context.data!, Int32(n + 1), 4194304)
                let image = UIImage(cgImage: context.makeImage()!)
                #endif
                retainImage(image, key: String(n) as NSString)
            }
        }
        // NSCache cost limits are advisory. Report actual survivors, including
        // when platform pressure evicts more or fewer than the nominal budget.
        print("Retained", count(), "of 48 four-MiB images. Budget", imageCache.totalCostLimit, "bytes")
        precondition(count() < 48, "No evictions observed")
        releaseCachedImages()
        precondition(count() == 0, "Pressure purge retained an image")
    }
}
Probe.verifyInlineImages()
Probe.run()
""" + preview + """
private let previews = NotePreviewImageDecoder.shared
let invalid = await previews.decode("data:image/png;base64,YWJj", compact: false)
precondition(invalid == nil)
precondition(NotePreviewImageDecoder.headerAspect(of: "data:image/png;base64,YWJj") == nil)
precondition(NotePreviewImageDecoder.headerAspect(of: "RED_IMAGE_DATA") == 1.5)
precondition(NotePreviewImageDecoder.headerAspect(of: "LARGE_IMAGE_DATA") == 4.0 / 3.0)
let tiny = await previews.decode("RED_IMAGE_DATA", compact: true)!
precondition(tiny.width == 96 && tiny.height == 64, "Small image was enlarged")
let jpeg = NSMutableData()
let destination = CGImageDestinationCreateWithData(jpeg, "public.jpeg" as CFString, 1, nil)!
CGImageDestinationAddImage(destination, tiny, [kCGImagePropertyOrientation: 6] as CFDictionary)
precondition(CGImageDestinationFinalize(destination))
let portrait = "data:image/jpeg;base64," + (jpeg as Data).base64EncodedString()
precondition(NotePreviewImageDecoder.headerAspect(of: portrait) == 2.0 / 3.0)
let rotated = await previews.decode(portrait, compact: false)!
precondition(rotated.width == 64 && rotated.height == 96, "Lost EXIF orientation")
for compact in [true, false] {
    let preview = await previews.decode("LARGE_IMAGE_DATA", compact: compact)!
    #if os(macOS)
    let edge = compact ? 768 : 2048
    #else
    let edge = compact ? 768 : 1536
    #endif
    precondition(preview.width == edge && preview.height == 3 * edge / 4)
    print("4096×3072 preview", preview.width, "×", preview.height, "bitmap bytes", preview.height * preview.bytesPerRow)
}
"""
probe = probe.replace("RED_IMAGE_DATA", red).replace("BLUE_IMAGE_DATA", blue)
large = "data:image/png;base64," + base64.b64encode(png(4096, 3072, b"\0\0\xff", 6)).decode("ascii")
probe = probe.replace("LARGE_IMAGE_DATA", large)
with tempfile.TemporaryDirectory() as folder:
    swift = pathlib.Path(folder) / "main.swift"
    binary = pathlib.Path(folder) / "probe"
    swift.write_text(probe)
    args = ["xcrun", "swiftc"]
    run = []
    if simulator:
        args = ["xcrun", "--sdk", "iphonesimulator", "swiftc"]
        sdk = subprocess.check_output(["xcrun", "--sdk", "iphonesimulator", "--show-sdk-path"], text=True).strip()
        args.extend(["-sdk", sdk, "-target", "arm64-apple-ios26.0-simulator"])
        run = ["xcrun", "simctl", "spawn", str(simulator).upper()]
    subprocess.run([*args, swift, "-o", binary], check=True)
    subprocess.run([*run, binary], check=True)
