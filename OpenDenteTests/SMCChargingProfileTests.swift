import XCTest
@testable import OpenDente

final class SMCChargingProfileTests: XCTestCase {

    // MARK: - Profile Declarations

    func testLegacyProfileCommands() {
        guard let profile = SMCChargingProfile.profile(for: .legacy) else {
            return XCTFail("Expected non-nil profile for .legacy")
        }

        XCTAssertEqual(profile.api, .legacy)
        XCTAssertEqual(profile.apiName, "legacy")
        XCTAssertEqual(profile.enableCharging, [
            SMCKeyWrite(key: "CH0B", bytes: [0x00]),
            SMCKeyWrite(key: "CH0C", bytes: [0x00]),
        ])
        XCTAssertEqual(profile.inhibitCharging, [
            SMCKeyWrite(key: "CH0B", bytes: [0x02]),
            SMCKeyWrite(key: "CH0C", bytes: [0x02]),
        ])
        XCTAssertEqual(profile.enableDischarge, [
            SMCKeyWrite(key: "CH0I", bytes: [0x01]),
        ])
        XCTAssertEqual(profile.disableDischarge, [
            SMCKeyWrite(key: "CH0I", bytes: [0x00]),
        ])
        XCTAssertEqual(
            profile.readback,
            SMCReadbackSpec(
                key: "CH0B",
                inhibitedByte: 0x02,
                normalByte: 0x00,
                expectedInhibitedHex: "02",
                expectedNormalHex: "00"
            )
        )
    }

    func testTahoeProfileCommands() {
        guard let profile = SMCChargingProfile.profile(for: .tahoe) else {
            return XCTFail("Expected non-nil profile for .tahoe")
        }

        XCTAssertEqual(profile.api, .tahoe)
        XCTAssertEqual(profile.apiName, "tahoe")
        XCTAssertEqual(profile.enableCharging, [
            SMCKeyWrite(key: "CHTE", bytes: [0x00, 0x00, 0x00, 0x00]),
        ])
        XCTAssertEqual(profile.inhibitCharging, [
            SMCKeyWrite(key: "CHTE", bytes: [0x01, 0x00, 0x00, 0x00]),
        ])
        XCTAssertEqual(profile.enableDischarge, [
            SMCKeyWrite(key: "CHIE", bytes: [0x08]),
        ])
        XCTAssertEqual(profile.disableDischarge, [
            SMCKeyWrite(key: "CHIE", bytes: [0x00]),
        ])
        XCTAssertEqual(
            profile.readback,
            SMCReadbackSpec(
                key: "CHTE",
                inhibitedByte: 0x01,
                normalByte: 0x00,
                expectedInhibitedHex: "01 00 00 00",
                expectedNormalHex: "00 00 00 00"
            )
        )
    }

    func testUnknownProfileReturnsNil() {
        XCTAssertNil(SMCChargingProfile.profile(for: .unknown))
    }

    func testProfileLookupByAPIName() {
        XCTAssertEqual(SMCChargingProfile.api(named: "tahoe"), .tahoe)
        XCTAssertEqual(SMCChargingProfile.api(named: "legacy"), .legacy)
        XCTAssertEqual(SMCChargingProfile.api(named: "unknown"), .unknown)
        XCTAssertEqual(SMCChargingProfile.api(named: "nonexistent"), .unknown)
    }

    // MARK: - Composite Sequences

    func testCompositeSequences() throws {
        let legacy = try XCTUnwrap(SMCChargingProfile.profile(for: .legacy))
        XCTAssertEqual(legacy.forceDischargeEnableWrites, [
            SMCKeyWrite(key: "CH0I", bytes: [0x01]),
            SMCKeyWrite(key: "CH0B", bytes: [0x02]),
            SMCKeyWrite(key: "CH0C", bytes: [0x02]),
        ])
        XCTAssertEqual(legacy.resetChargingWrites, [
            SMCKeyWrite(key: "CH0I", bytes: [0x00]),
            SMCKeyWrite(key: "CH0B", bytes: [0x00]),
            SMCKeyWrite(key: "CH0C", bytes: [0x00]),
        ])

        let tahoe = try XCTUnwrap(SMCChargingProfile.profile(for: .tahoe))
        XCTAssertEqual(tahoe.forceDischargeEnableWrites, [
            SMCKeyWrite(key: "CHIE", bytes: [0x08]),
            SMCKeyWrite(key: "CHTE", bytes: [0x01, 0x00, 0x00, 0x00]),
        ])
        XCTAssertEqual(tahoe.resetChargingWrites, [
            SMCKeyWrite(key: "CHIE", bytes: [0x00]),
            SMCKeyWrite(key: "CHTE", bytes: [0x00, 0x00, 0x00, 0x00]),
        ])
    }

    // MARK: - Capability Detection

    func testDetectProfilePriority() {
        let bothKeys = SMCChargingProfile.detect { key in
            key == "CHTE" || key == "CH0B"
        }
        XCTAssertEqual(bothKeys?.api, .tahoe)

        let legacyOnly = SMCChargingProfile.detect { key in
            key == "CH0B"
        }
        XCTAssertEqual(legacyOnly?.api, .legacy)

        let none = SMCChargingProfile.detect { _ in false }
        XCTAssertNil(none)
    }

    // MARK: - Pure Readback Verification

    func testVerifyReadback() throws {
        let tahoe = try XCTUnwrap(SMCChargingProfile.profile(for: .tahoe))

        XCTAssertEqual(
            SMCChargingProfile.verifyReadback(
                bytes: [0x01, 0x00, 0x00, 0x00],
                inhibited: true,
                spec: tahoe.readback
            ),
            .matched(actualHex: "01 00 00 00")
        )

        XCTAssertEqual(
            SMCChargingProfile.verifyReadback(
                bytes: [0x00, 0x00, 0x00, 0x00],
                inhibited: true,
                spec: tahoe.readback
            ),
            .mismatch(actualHex: "00 00 00 00", expectedHex: "01 00 00 00")
        )

        XCTAssertEqual(
            SMCChargingProfile.verifyReadback(
                bytes: [],
                inhibited: false,
                spec: tahoe.readback
            ),
            .mismatch(actualHex: "", expectedHex: "00 00 00 00")
        )
    }

    // MARK: - Imperative Batch Execution

    func testBatchExecuteWritesInOrderAndPropagatesError() throws {
        enum StubError: Error, Equatable { case writeFailed }

        final class MockWriter: SMCKeyWriting {
            var recorded: [SMCKeyWrite] = []
            var failOnKey: String?

            func writeKey(_ key: String, bytes: [UInt8]) throws {
                if key == failOnKey {
                    throw StubError.writeFailed
                }
                recorded.append(SMCKeyWrite(key: key, bytes: bytes))
            }
        }

        let writer = MockWriter()
        let writes = [
            SMCKeyWrite(key: "CH0I", bytes: [0x01]),
            SMCKeyWrite(key: "CH0B", bytes: [0x02]),
            SMCKeyWrite(key: "CH0C", bytes: [0x02]),
        ]
        try writer.execute(writes)
        XCTAssertEqual(writer.recorded, writes)

        let failingWriter = MockWriter()
        failingWriter.failOnKey = "CH0B"
        XCTAssertThrowsError(try failingWriter.execute(writes)) { error in
            XCTAssertEqual(error as? StubError, .writeFailed)
        }
        XCTAssertEqual(failingWriter.recorded, [SMCKeyWrite(key: "CH0I", bytes: [0x01])])
    }
}
