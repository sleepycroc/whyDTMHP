import XCTest
@testable import whyDTMHP

final class DrawingDocumentTests: XCTestCase {
    @MainActor
    func testUntitledDocumentReportsUnsupportedWrite() {
        let document = DrawingDocument()

        XCTAssertThrowsError(try document.data(ofType: "io.github.sleepycroc.whydtmhp.document")) { error in
            XCTAssertEqual((error as? CocoaError)?.code, .fileWriteUnsupportedScheme)
        }
    }
}
