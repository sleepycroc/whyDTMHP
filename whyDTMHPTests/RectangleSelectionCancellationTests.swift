import AppKit
import XCTest
@testable import whyDTMHP

extension RectangleSelectionTests {
    @MainActor
    func testSpaceCancelsNewMarqueeWithoutSelectingOrEditing() throws {
        let fixture = try Fixture()
        let before = try XCTUnwrap(fixture.canvas.image.dataProvider?.data) as Data
        let drag = CGPoint(x: 16, y: 14)
        let end = CGPoint(x: 20, y: 17)
        let window = fixture.hostWindow()
        defer { withExtendedLifetime(window) {} }
        let blank = try fixture.render().tiffRepresentation
        try fixture.beginDrag(from: CGPoint(x: 5, y: 5), to: drag)
        XCTAssertNotEqual(try fixture.render().tiffRepresentation, blank)

        fixture.view.keyDown(with: try key(" "))
        XCTAssertEqual(try fixture.render().tiffRepresentation, blank, "Space clears the working marquee")
        try fixture.finishDrag(at: end)

        XCTAssertEqual(fixture.view.canvasPoint(for: end), drag)
        XCTAssertFalse(fixture.tool.canEditSelection)
        XCTAssertFalse(fixture.undo.canUndo)
        XCTAssertEqual(try XCTUnwrap(fixture.canvas.image.dataProvider?.data) as Data, before)
    }

    @MainActor
    func testSpaceCancelsFloatingMoveAndRestoresItsPriorUncommittedPosition() throws {
        let fixture = try Fixture()
        let before = try XCTUnwrap(fixture.canvas.image.dataProvider?.data) as Data
        let window = fixture.hostWindow()
        defer { withExtendedLifetime(window) {} }
        try fixture.movePatch()
        let drag = CGPoint(x: 40, y: 19)
        let end = CGPoint(x: 44, y: 22)
        try fixture.beginDrag(from: CGPoint(x: 26, y: 14), to: drag)
        XCTAssertRed(try sample(fixture, at: drag))

        fixture.view.keyDown(with: try key(" "))
        try fixture.finishDrag(at: end)

        XCTAssertEqual(fixture.view.canvasPoint(for: end), drag)
        XCTAssertTrue(fixture.tool.canEditSelection, "The restored floating selection must be usable")
        XCTAssertFalse(fixture.undo.canUndo, "Panning must not commit an outstanding move")
        XCTAssertEqual(try XCTUnwrap(fixture.canvas.image.dataProvider?.data) as Data, before)
        XCTAssertRed(try sample(fixture, at: CGPoint(x: 30, y: 17)))
        XCTAssertEqual(try sample(fixture, at: end), white)
    }

    @MainActor
    private func sample(_ fixture: Fixture, at point: CGPoint) throws -> [Int] {
        let bitmap = try fixture.render()
        let scale = bitmap.pixelsWide / Int(fixture.view.bounds.width)
        return try rgba(bitmap, Int(point.x) * scale, Int(point.y) * scale)
    }
}
