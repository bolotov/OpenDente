import Foundation

/// Declarative representation of a single SMC key write.
struct SMCKeyWrite: Equatable {
    let key: String
    let bytes: [UInt8]
}

/// Declarative readback expectation for verifying a charge-gate write.
struct SMCReadbackSpec: Equatable {
    let key: String
    let inhibitedByte: UInt8
    let normalByte: UInt8
    let expectedInhibitedHex: String
    let expectedNormalHex: String

    func expectedByte(inhibited: Bool) -> UInt8 {
        inhibited ? inhibitedByte : normalByte
    }

    func expectedHex(inhibited: Bool) -> String {
        inhibited ? expectedInhibitedHex : expectedNormalHex
    }
}

/// Outcome of comparing readback bytes against an `SMCReadbackSpec`.
enum SMCReadbackResult: Equatable {
    case matched(actualHex: String)
    case mismatch(actualHex: String, expectedHex: String)
}

/// Capability boundary for executing declarative SMC key writes.
protocol SMCKeyWriting {
    func writeKey(_ key: String, bytes: [UInt8]) throws
}

extension SMCKeyWriting {
    /// Executes a declarative sequence of SMC key writes in order.
    func execute(_ writes: [SMCKeyWrite]) throws {
        for write in writes {
            try writeKey(write.key, bytes: write.bytes)
        }
    }
}

/// Declarative hardware/OS charging profile encapsulating all SMC register mappings
/// for a given `SMCChargingAPI` generation.
struct SMCChargingProfile: Equatable {
    let api: SMCChargingAPI
    let apiName: String
    let probeKey: String
    let enableCharging: [SMCKeyWrite]
    let inhibitCharging: [SMCKeyWrite]
    let enableDischarge: [SMCKeyWrite]
    let disableDischarge: [SMCKeyWrite]
    let readback: SMCReadbackSpec

    /// Composite write sequence for enabling force discharge (discharge + inhibit charging).
    var forceDischargeEnableWrites: [SMCKeyWrite] {
        enableDischarge + inhibitCharging
    }

    /// Composite write sequence for resetting charging state (stop discharge + enable charging).
    var resetChargingWrites: [SMCKeyWrite] {
        disableDischarge + enableCharging
    }
}

extension SMCChargingProfile {
    /// Legacy SMC profile (CH0B/CH0C/CH0I) — typical on M1/M2/M3 and macOS 14 Sonoma / 15 Sequoia.
    static let legacy = SMCChargingProfile(
        api: .legacy,
        apiName: "legacy",
        probeKey: "CH0B",
        enableCharging: [
            SMCKeyWrite(key: "CH0B", bytes: [0x00]),
            SMCKeyWrite(key: "CH0C", bytes: [0x00]),
        ],
        inhibitCharging: [
            SMCKeyWrite(key: "CH0B", bytes: [0x02]),
            SMCKeyWrite(key: "CH0C", bytes: [0x02]),
        ],
        enableDischarge: [
            SMCKeyWrite(key: "CH0I", bytes: [0x01]),
        ],
        disableDischarge: [
            SMCKeyWrite(key: "CH0I", bytes: [0x00]),
        ],
        readback: SMCReadbackSpec(
            key: "CH0B",
            inhibitedByte: 0x02,
            normalByte: 0x00,
            expectedInhibitedHex: "02",
            expectedNormalHex: "00"
        )
    )

    /// Tahoe+ SMC profile (CHTE/CHIE) — macOS 26 Tahoe / 27 Golden Gate and newer Apple Silicon.
    static let tahoe = SMCChargingProfile(
        api: .tahoe,
        apiName: "tahoe",
        probeKey: "CHTE",
        enableCharging: [
            SMCKeyWrite(key: "CHTE", bytes: [0x00, 0x00, 0x00, 0x00]),
        ],
        inhibitCharging: [
            SMCKeyWrite(key: "CHTE", bytes: [0x01, 0x00, 0x00, 0x00]),
        ],
        enableDischarge: [
            SMCKeyWrite(key: "CHIE", bytes: [0x08]),
        ],
        disableDischarge: [
            SMCKeyWrite(key: "CHIE", bytes: [0x00]),
        ],
        readback: SMCReadbackSpec(
            key: "CHTE",
            inhibitedByte: 0x01,
            normalByte: 0x00,
            expectedInhibitedHex: "01 00 00 00",
            expectedNormalHex: "00 00 00 00"
        )
    )

    /// Ordered from newest/most-specific to oldest for capability-based SMC probing.
    static let orderedProfiles: [SMCChargingProfile] = [
        .tahoe,
        .legacy,
    ]

    /// Pure lookup from `SMCChargingAPI` to its declarative profile.
    static func profile(for api: SMCChargingAPI) -> SMCChargingProfile? {
        orderedProfiles.first { $0.api == api }
    }

    /// Pure lookup from helper API string (e.g. `"tahoe"`, `"legacy"`) to `SMCChargingAPI`.
    static func api(named name: String) -> SMCChargingAPI {
        orderedProfiles.first { $0.apiName == name }?.api ?? .unknown
    }

    /// Probes SMC key capability in priority order without relying on OS version numbers.
    static func detect(keyExists: (String) -> Bool) -> SMCChargingProfile? {
        orderedProfiles.first { keyExists($0.probeKey) }
    }

    /// Formats bytes as uppercase space-separated hex (e.g. `"01 00 00 00"`).
    static func hexString(_ bytes: [UInt8]) -> String {
        bytes.map { String(format: "%02X", $0) }.joined(separator: " ")
    }

    /// Pure verification of readback bytes against an `SMCReadbackSpec`.
    static func verifyReadback(
        bytes: [UInt8],
        inhibited: Bool,
        spec: SMCReadbackSpec
    ) -> SMCReadbackResult {
        let actualHex = hexString(bytes)
        let expectedByte = spec.expectedByte(inhibited: inhibited)
        guard let firstByte = bytes.first, firstByte == expectedByte else {
            return .mismatch(
                actualHex: actualHex,
                expectedHex: spec.expectedHex(inhibited: inhibited)
            )
        }
        return .matched(actualHex: actualHex)
    }
}
