"""Exercise the production note image cache in isolation on Mac or an explicit QA simulator."""
import argparse
import pathlib
import subprocess
import tempfile
import uuid

root = pathlib.Path(__file__).resolve().parents[3]
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--simulator", type=uuid.UUID, help="Booted, isolated iOS simulator UDID")
simulator = parser.parse_args().simulator
source = (root / "apple/Shared/NoteTableLayout.swift").read_text()
start = source.index("    nonisolated(unsafe) private static let imageCache")
end = source.index("    /// Posted on the main thread", start)
probe = """
#if os(macOS)
import AppKit
typealias PlatformImage = NSImage
#else
import UIKit
typealias PlatformImage = UIImage
#endif

enum Probe {
""" + source[start:end] + """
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
Probe.run()
"""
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
