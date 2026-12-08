import CoreGraphics
import Foundation

/// Times the app's own HistoryBitmap on one full canvas; compiled together with whyDTMHP/HistoryBitmap.swift.
@main
struct UndoSnapshot {
    static let width = 2560, height = 1800, runs = 11

    static func main() {
        print("undo_snapshot_canvas=\(width)x\(height) rgba8 (\(width * 4 * height) bytes), \(runs) runs, main thread")
        for (name, fill) in [("blank", fillWhite), ("noise", fillNoise)] as [(String, (UnsafeMutableRawBufferPointer) -> Void)] {
            measure(name, fill)
        }
    }

    private static func measure(_ name: String, _ fill: (UnsafeMutableRawBufferPointer) -> Void) {
        // Same layout as Canvas.makeBitmap: sRGB, premultiplied RGBA8, 16-byte aligned rows.
        guard let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGBitmapInfo.byteOrder32Big.rawValue | CGImageAlphaInfo.premultipliedLast.rawValue
        ), let data = context.data else { fatalError("Cannot allocate the canvas bitmap") }
        fill(UnsafeMutableRawBufferPointer(start: data, count: context.bytesPerRow * height))

        var capture: [Double] = [], restore: [Double] = []
        var stored = 0
        for _ in 0..<runs {
            let start = DispatchTime.now().uptimeNanoseconds
            guard let image = context.makeImage() else { fatalError("Cannot snapshot the canvas bitmap") }
            let snapshot = HistoryBitmap(image)
            let captured = DispatchTime.now().uptimeNanoseconds
            let restored = snapshot.image
            precondition(restored.dataProvider?.data.map { CFDataGetLength($0) } == context.bytesPerRow * height)
            let end = DispatchTime.now().uptimeNanoseconds
            capture.append(Double(captured - start) / 1e6)
            restore.append(Double(end - captured) / 1e6)
            stored = snapshot.byteCount
        }
        print("undo_snapshot_\(name)_stored_bytes=\(stored)")
        print("undo_snapshot_\(name)_capture_ms=\(format(capture)) (median \(String(format: "%.3f", median(capture))))")
        print("undo_snapshot_\(name)_restore_ms=\(format(restore)) (median \(String(format: "%.3f", median(restore))))")
    }

    private static func fillWhite(_ pixels: UnsafeMutableRawBufferPointer) {
        pixels.initializeMemory(as: UInt8.self, repeating: 0xFF)
    }

    private static func fillNoise(_ pixels: UnsafeMutableRawBufferPointer) {
        arc4random_buf(pixels.baseAddress!, pixels.count)
        // Opaque alpha keeps every byte a valid premultiplied pixel.
        for offset in Swift.stride(from: 3, to: pixels.count, by: 4) { pixels[offset] = 0xFF }
    }

    private static func median(_ values: [Double]) -> Double { values.sorted()[values.count / 2] }
    private static func format(_ values: [Double]) -> String {
        values.map { String(format: "%.3f", $0) }.joined(separator: ",")
    }
}
