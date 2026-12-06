import XCTest
@testable import OpenDente

final class AppSettingsTests: XCTestCase {

    private let suiteName = "com.opendente.tests.settings"
    private var settings: AppSettings!

    @MainActor
    override func setUp() {
        super.setUp()
        let defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)
        settings = AppSettings(defaults: defaults)
    }

    @MainActor
    override func tearDown() {
        UserDefaults.standard.removePersistentDomain(forName: suiteName)
        settings = nil
        super.tearDown()
    }

    // MARK: - Charge Limit Validation

    @MainActor
    func testChargeLimit_defaultIs80() {
        XCTAssertEqual(settings.chargeLimit, 80)
    }

    @MainActor
    func testChargeLimit_clampsToMin20() {
        settings.chargeLimit = 5
        XCTAssertEqual(settings.chargeLimit, 20)
    }

    @MainActor
    func testChargeLimit_clampsToMax100() {
        settings.chargeLimit = 150
        XCTAssertEqual(settings.chargeLimit, 100)
    }

    @MainActor
    func testChargeLimit_acceptsValidValues() {
        for value in [20, 50, 80, 100] {
            settings.chargeLimit = value
            XCTAssertEqual(settings.chargeLimit, value)
        }
    }

    @MainActor
    func testChargeLimit_negativeClampsToMin() {
        settings.chargeLimit = -10
        XCTAssertEqual(settings.chargeLimit, 20)
    }

    // MARK: - Sailing Range Validation

    @MainActor
    func testSailingRange_defaultIs10() {
        XCTAssertEqual(settings.sailingRange, 10)
    }

    @MainActor
    func testSailingRange_clampsToMin2() {
        settings.sailingRange = 0
        XCTAssertEqual(settings.sailingRange, 2)
    }

    @MainActor
    func testSailingRange_clampsToMax25() {
        settings.sailingRange = 50
        XCTAssertEqual(settings.sailingRange, 25)
    }

    // MARK: - Sailing Lower Bound

    @MainActor
    func testSailingLowerBound_calculated() {
        settings.chargeLimit = 80
        settings.sailingRange = 10
        XCTAssertEqual(settings.sailingLowerBound, 70)
    }

    @MainActor
    func testSailingLowerBound_neverNegative() {
        settings.chargeLimit = 20
        settings.sailingRange = 25
        XCTAssertGreaterThanOrEqual(settings.sailingLowerBound, 0,
            "Sailing lower bound must never be negative")
    }

    @MainActor
    func testSailingLowerBound_alwaysLessThanLimit() {
        for limit in stride(from: 20, through: 100, by: 5) {
            settings.chargeLimit = limit
            settings.sailingRange = 10
            XCTAssertLessThan(settings.sailingLowerBound, settings.chargeLimit,
                "Lower bound must be less than limit (limit=\(limit))")
        }
    }

    // MARK: - Boolean Defaults

    @MainActor
    func testBooleanDefaults_trueByDefault() {
        XCTAssertTrue(settings.chargingEnabled)
        XCTAssertTrue(settings.sailingModeEnabled)
        XCTAssertTrue(settings.heatProtectionEnabled)
        XCTAssertTrue(settings.statusBarShowPercentage)
        XCTAssertTrue(settings.statusBarShowMode)
        XCTAssertTrue(settings.showPowerFlow)
        XCTAssertTrue(settings.controlMagSafeLED)
        XCTAssertTrue(settings.showNotifications)
        XCTAssertTrue(settings.notifyChargeLimitReached)
        XCTAssertTrue(settings.notifyTopUpComplete)
        XCTAssertTrue(settings.notifyHeatProtection)
        XCTAssertTrue(settings.notifyDischargeComplete)
    }

    @MainActor
    func testBooleanDefaults_falseByDefault() {
        XCTAssertFalse(settings.automaticDischarge)
        XCTAssertFalse(settings.stopChargingWhenSleeping)
        XCTAssertFalse(settings.disableSleepUntilChargeLimit)
        XCTAssertFalse(settings.statusBarShowTemperature)
        XCTAssertFalse(settings.statusBarShowPower)
        XCTAssertFalse(settings.magSafeLEDOffWhenInactive)
        XCTAssertFalse(settings.launchAtLogin)
        XCTAssertFalse(settings.useHardwareBatteryPercentage)
    }
}
