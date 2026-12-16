import XCTest
@testable import ExplodingFistCore

final class DeterminismTraceTests: XCTestCase {
    func testScriptedTraceIsBitIdenticalAcrossRuns() {
        let a = Trace.runDeterministicTrace()
        let b = Trace.runDeterministicTrace()
        XCTAssertEqual(a, b)
        XCTAssertTrue(a.summary.hasPrefix("TRACE OK ticks=480"))
        XCTAssertNotEqual(a.checksum, 0)
    }
}
