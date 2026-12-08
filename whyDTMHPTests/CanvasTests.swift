import CoreGraphics
import XCTest
@testable import whyDTMHP

final class CanvasTests: XCTestCase {
    private let white: UInt32 = 0xffffffff
    private let red: UInt32 = 0xff0000ff
    private let blue: UInt32 = 0x0000ffff
    private let clear: UInt32 = 0x00000000

    @MainActor
    func testEditChangesOnlyDirtyPixelsAndReportsBeforeAndAfter() throws {
        let canvas = try makeCanvas()
        let seed = CGRect(x: 1, y: 0, width: 1, height: 1)
        canvas.edit(dirtyRect: seed) { context in
            context.setFillColor(red: 1, green: 0, blue: 0, alpha: 1)
            context.fill(seed)
        }
        let dirty = CGRect(x: 1, y: 0, width: 2, height: 2)
        var edits: [(CGRect, CGImage, CGImage)] = []
        canvas.onEdit = { edits.append(($0, $1, $2)) }

        canvas.edit(dirtyRect: dirty) { context in
            context.resetClip()
            context.setBlendMode(.copy)
            context.setFillColor(red: 0, green: 0, blue: 1, alpha: 1)
            context.fill(CGRect(x: 0, y: 1, width: 3, height: 2))
        }

        XCTAssertEqual(try pixels(canvas.image), [white, red, white, white, blue, blue, white, white, white])
        XCTAssertEqual(edits.map(\.0), [dirty])
        let (_, before, after) = try XCTUnwrap(edits.first)
        XCTAssertEqual(try pixels(before), [red, white, white, white])
        XCTAssertEqual(try pixels(after), [red, white, blue, blue])
    }

    @MainActor
    func testShrinkReportsTheFullOldBitmapAndKeepsTheTopLeft() throws {
        let canvas = try makeCanvas()
        let croppedPixel = CGRect(x: 2, y: 2, width: 1, height: 1)
        canvas.edit(dirtyRect: croppedPixel) { context in
            context.setFillColor(red: 1, green: 0, blue: 0, alpha: 1)
            context.fill(croppedPixel)
        }
        let retainedPixel = CGRect(x: 0, y: 0, width: 1, height: 1)
        canvas.edit(dirtyRect: retainedPixel) { context in
            context.setFillColor(red: 0, green: 0, blue: 1, alpha: 1)
            context.fill(retainedPixel)
        }
        var replacements: [(CGImage, CGImage)] = []
        canvas.onReplace = { replacements.append(($0, $1)) }

        try canvas.resize(to: CGSize(width: 2, height: 2), anchor: .topLeft, fill: CGColor(gray: 1, alpha: 1))

        XCTAssertEqual(replacements.count, 1)
        let (old, new) = try XCTUnwrap(replacements.first)
        XCTAssertEqual(old.width, 3)
        XCTAssertEqual(old.height, 3)
        XCTAssertEqual(try pixels(old), [blue, white, white, white, white, white, white, white, red])
        XCTAssertEqual(try pixels(new), [blue, white, white, white])
        XCTAssertEqual(canvas.bounds.size, CGSize(width: 2, height: 2))
        XCTAssertEqual(try pixels(canvas.image), [blue, white, white, white])
    }

    @MainActor
    func testResizeFillsOnlyTheNewArea() throws {
        let canvas = try makeCanvas()
        let topLeft = CGRect(x: 0, y: 0, width: 1, height: 1)
        canvas.edit(dirtyRect: topLeft) { $0.clear(topLeft) }
        let sRGB = try XCTUnwrap(CGColorSpace(name: CGColorSpace.sRGB))
        let fill = try XCTUnwrap(CGColor(colorSpace: sRGB, components: [1, 0, 0, 1]))

        try canvas.resize(to: CGSize(width: 4, height: 4), anchor: .topLeft, fill: fill)

        XCTAssertEqual(try pixels(canvas.image), [
            clear, white, white, red,
            white, white, white, red,
            white, white, white, red,
            red, red, red, red,
        ])
    }

    @MainActor
    func testReplaceInstallsTheIncomingBitmapAndReportsBothImages() throws {
        let canvas = try makeCanvas()
        let incoming = Canvas()
        try incoming.resize(to: CGSize(width: 1, height: 1), anchor: .topLeft, fill: CGColor(gray: 1, alpha: 1))
        incoming.edit(dirtyRect: incoming.bounds) { context in
            context.setFillColor(red: 1, green: 0, blue: 0, alpha: 1)
            context.fill(incoming.bounds)
        }
        var replacements: [(CGImage, CGImage)] = []
        canvas.onReplace = { replacements.append(($0, $1)) }

        try canvas.replace(with: incoming.image)

        XCTAssertEqual(replacements.count, 1)
        let (old, new) = try XCTUnwrap(replacements.first)
        XCTAssertEqual(try pixels(old), Array(repeating: white, count: 9))
        XCTAssertEqual(try pixels(new), [red])
        XCTAssertEqual(canvas.bounds.size, CGSize(width: 1, height: 1))
        XCTAssertEqual(try pixels(canvas.image), [red])
    }

    @MainActor
    func testGroupCallbacksBracketEditsWithoutGroupingStandaloneEdits() {
        let canvas = Canvas()
        let dot = CGRect(x: 0, y: 0, width: 1, height: 1)
        var events: [String] = []
        canvas.onBeginGroup = { events.append("begin \($0)") }
        canvas.onEdit = { _, _, _ in events.append("edit") }
        canvas.onEndGroup = { events.append("end") }

        canvas.edit(dirtyRect: dot) { $0.clear(dot) }
        canvas.beginGroup(name: "Stroke")
        canvas.edit(dirtyRect: dot) { $0.fill(dot) }
        canvas.edit(dirtyRect: dot) { $0.clear(dot) }
        canvas.endGroup()
        canvas.edit(dirtyRect: dot) { $0.fill(dot) }

        XCTAssertEqual(events, ["edit", "begin Stroke", "edit", "edit", "end", "edit"])
    }

    @MainActor
    private func makeCanvas() throws -> Canvas {
        let canvas = Canvas()
        try canvas.resize(to: CGSize(width: 3, height: 3), anchor: .topLeft, fill: CGColor(gray: 1, alpha: 1))
        return canvas
    }

    private func pixels(_ image: CGImage) throws -> [UInt32] {
        let data = try XCTUnwrap(image.dataProvider?.data) as Data
        return (0..<image.height).flatMap { row in
            (0..<image.width).map { column in
                let offset = row * image.bytesPerRow + column * 4
                return data[offset..<(offset + 4)].reduce(0) { ($0 << 8) | UInt32($1) }
            }
        }
    }
}
