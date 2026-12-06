import AppKit
import Foundation
import OSLog
import os.log

private let log = Logger(subsystem: "com.opendente.app", category: "Diagnostics")

/// One-click diagnostic report generator for troubleshooting.
/// Collects system info, current state, settings, and recent logs into a text file.
@MainActor
enum DiagnosticExporter {

    /// Show save panel and write diagnostic report.
    static func exportWithSavePanel() {
        let panel = NSSavePanel()
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        let timestamp = formatter.string(from: Date())
        panel.nameFieldStringValue = "OpenDente-Diagnostics-\(timestamp).txt"
        panel.allowedContentTypes = [.plainText]
        panel.canCreateDirectories = true

        guard panel.runModal() == .OK, let url = panel.url else { return }

        let report = generateReport()
        do {
            try report.write(to: url, atomically: true, encoding: .utf8)
            log.notice("Diagnostic report exported")
            NSWorkspace.shared.activateFileViewerSelecting([url])
        } catch {
            log.error("Failed to export diagnostic report: \(error.localizedDescription, privacy: .public)")
            let alert = NSAlert()
            alert.messageText = "Export Failed"
            alert.informativeText = error.localizedDescription
            alert.alertStyle = .warning
            alert.runModal()
        }
    }

    /// Generate the full diagnostic report text.
    static func generateReport() -> String {
        let appVersion = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
        let buildNumber = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?"
        let os = ProcessInfo.processInfo.operatingSystemVersion
        let osStr = "\(os.majorVersion).\(os.minorVersion).\(os.patchVersion)"

        var model = "unknown"
        var size = 0
        if sysctlbyname("hw.model", nil, &size, nil, 0) == 0 {
            var buf = [CChar](repeating: 0, count: size)
            if sysctlbyname("hw.model", &buf, &size, nil, 0) == 0 {
                model = String(decoding: buf.prefix(while: { $0 != 0 }).map { UInt8(bitPattern: $0) }, as: UTF8.self)
            }
        }

        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime]

        let charging = ChargingManager.shared
        let battery = BatteryService.shared
        let settings = AppSettings.shared
        let state = battery.batteryState
        let pct = state.effectivePercentage(useHardware: settings.useHardwareBatteryPercentage)

        var lines: [String] = []

        // Header
        lines.append("=== OpenDente Diagnostic Report ===")
        lines.append("Generated: \(iso.string(from: Date()))")
        lines.append("App Version: \(appVersion) (\(buildNumber))")
        lines.append("Helper Version: \(charging.helperVersion ?? "unknown")")
        lines.append("macOS: \(osStr)")
        lines.append("Model: \(model)")
        lines.append("")

        // Current State
        lines.append("=== Current State ===")
        lines.append("Mode: \(charging.mode.displayName)")
        lines.append("Charge Limit: \(settings.chargeLimit)%")

        var sailingDesc = "Sailing: \(settings.sailingModeEnabled ? "on" : "off")"
        if settings.sailingModeEnabled {
            sailingDesc += " (range: \(settings.sailingRange)%, lower bound: \(settings.sailingLowerBound)%)"
        }
        lines.append(sailingDesc)

        var heatDesc = "Heat Protection: \(settings.heatProtectionEnabled ? "on" : "off")"
        if settings.heatProtectionEnabled {
            heatDesc += " (threshold: \(String(format: "%.1f", settings.heatProtectionTemp))°C)"
        }
        lines.append(heatDesc)

        var batteryDesc = "Battery: \(pct)%"
        if let temp = state.temperature {
            batteryDesc += ", \(String(format: "%.1f", temp))°C"
        }
        batteryDesc += ", \(state.isPluggedIn ? "plugged in" : "on battery")"
        batteryDesc += ", \(state.isCharging ? "charging" : "not charging")"
        lines.append(batteryDesc)

        let apiName = SMCChargingProfile.profile(for: charging.chargingAPI)?.apiName ?? "unknown"
        lines.append("Charging API: \(apiName)")
        lines.append("Helper: \(HelperInstaller.statusDescription)")
        lines.append("SMC Available: \(battery.smcAvailable ? "Yes" : "No")")

        if let reason = state.notChargingReason, reason != 0 {
            lines.append("NotChargingReason: 0x\(String(reason, radix: 16, uppercase: true))")
        }
        if let reason = state.chargerInhibitReason, reason != 0 {
            lines.append("ChargerInhibitReason: 0x\(String(reason, radix: 16, uppercase: true))")
        }
        if charging.systemChargeLimitConflict {
            lines.append("System Charge Limit Conflict: YES")
        }
        lines.append("")

        // Settings
        lines.append("=== Settings ===")
        lines.append("Automatic Discharge: \(settings.automaticDischarge ? "on" : "off")")
        var ledDesc = "Control MagSafe LED: \(settings.controlMagSafeLED ? "on" : "off")"
        if settings.controlMagSafeLED {
            ledDesc += " (off when inactive: \(settings.magSafeLEDOffWhenInactive ? "on" : "off"))"
        }
        lines.append(ledDesc)
        lines.append("Stop Charging When Sleeping: \(settings.stopChargingWhenSleeping ? "on" : "off")")
        lines.append("Disable Sleep Until Charge Limit: \(settings.disableSleepUntilChargeLimit ? "on" : "off")")
        lines.append("Use Hardware Battery Percentage: \(settings.useHardwareBatteryPercentage ? "on" : "off")")
        lines.append("")

        // Logs
        lines.append("=== Logs (last 3 days) ===")
        appendLogs(&lines)

        return lines.joined(separator: "\n")
    }

    // MARK: - Private

    private static func appendLogs(_ lines: inout [String]) {
        do {
            let store = try OSLogStore(scope: .system)
            let threeDaysAgo = Date().addingTimeInterval(-3 * 24 * 60 * 60)
            let position = store.position(date: threeDaysAgo)
            let predicate = NSPredicate(
                format: "subsystem == 'com.opendente.app' OR subsystem == 'com.opendente.helper'"
            )

            let entries = try store.getEntries(at: position, matching: predicate)
            let dateFormatter = DateFormatter()
            dateFormatter.dateFormat = "yyyy-MM-dd HH:mm:ss.SSS"

            var count = 0
            for entry in entries {
                guard let logEntry = entry as? OSLogEntryLog else { continue }
                let ts = dateFormatter.string(from: logEntry.date)
                let level = levelString(logEntry.level)
                lines.append("\(ts) [\(logEntry.subsystem):\(logEntry.category)] [\(level)] \(logEntry.composedMessage)")
                count += 1
            }

            if count == 0 {
                lines.append("(No log entries found in the last 3 days)")
            } else {
                lines.append("")
                lines.append("(\(count) log entries)")
            }
        } catch {
            lines.append("(Failed to read log store: \(error.localizedDescription))")
            lines.append("(Fallback: run in Terminal: log show --predicate 'subsystem == \"com.opendente.app\" OR subsystem == \"com.opendente.helper\"' --last 3d --info)")
        }
    }

    private static func levelString(_ level: OSLogEntryLog.Level) -> String {
        switch level {
        case .debug:       return "debug"
        case .info:        return "info"
        case .notice:      return "notice"
        case .error:       return "error"
        case .fault:       return "fault"
        case .undefined:   return "undefined"
        @unknown default:  return "unknown"
        }
    }
}
