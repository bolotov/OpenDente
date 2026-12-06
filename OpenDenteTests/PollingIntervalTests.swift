import XCTest
@testable import OpenDente

final class PollingIntervalTests: XCTestCase {

    @MainActor
    func testPollingInterval_isFixed2s() {
        XCTAssertEqual(BatteryService.pollingInterval, 2)
    }
}
