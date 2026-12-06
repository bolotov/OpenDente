import AppKit
import Foundation
import UserNotifications
import os.log

private let log = Logger(subsystem: "com.opendente.app", category: "Notifications")

/// Sends macOS notifications for key charging events.
/// Anti-spam: blocks the same event from firing twice in a row.
@MainActor
final class NotificationService: NSObject, ObservableObject, UNUserNotificationCenterDelegate {

    static let shared = NotificationService()

    /// Current macOS notification authorization status (observed by UI)
    @Published private(set) var authorizationStatus: UNAuthorizationStatus = .notDetermined

    override init() {
        super.init()
        UNUserNotificationCenter.current().delegate = self
        Task {
            await checkAuthorizationStatus()
        }
    }

    /// Refresh current notification authorization status from system
    func checkAuthorizationStatus() async {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        authorizationStatus = settings.authorizationStatus
    }

    /// Show banner + play sound even when the app is frontmost.
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .sound])
    }

    enum Event: String, Equatable {
        case chargeLimitReached
        case topUpComplete
        case heatProtection
        case dischargeComplete
        case systemChargeLimitConflict
        case inhibitFailed
        case powerDisconnected
    }

    /// Last event sent — used to prevent duplicate notifications.
    /// Internal for testability.
    var lastEvent: Event?

    func requestPermission() {
        Task {
            let center = UNUserNotificationCenter.current()
            let settings = await center.notificationSettings()
            self.authorizationStatus = settings.authorizationStatus

            guard settings.authorizationStatus == .notDetermined else {
                if settings.authorizationStatus == .denied {
                    log.info("Notification permission previously denied — user must enable in System Settings")
                }
                return
            }

            // Menu bar apps (.accessory) can't show the permission dialog
            // unless temporarily brought to the foreground as a regular app.
            NSApp.setActivationPolicy(.regular)
            NSApp.activate(ignoringOtherApps: true)

            do {
                let granted = try await center.requestAuthorization(options: [.alert, .sound])
                self.authorizationStatus = granted ? .authorized : .denied
                log.info("Notification permission: \(granted ? "granted" : "denied", privacy: .public)")
            } catch {
                log.error("Notification permission error: \(error.localizedDescription, privacy: .public)")
            }

            NSApp.setActivationPolicy(.accessory)
        }
    }

    func send(_ event: Event, settings: AppSettings) {
        guard settings.showNotifications else { return }
        guard isEnabled(event, settings: settings) else { return }
        guard event != lastEvent else { return }
        lastEvent = event

        let content = UNMutableNotificationContent()
        switch event {
        case .chargeLimitReached:
            content.title = "Charge Limit Reached"
            content.body = "Battery has reached your charge limit. Charging paused."
        case .topUpComplete:
            content.title = "Top Up Complete"
            content.body = "Battery is fully charged at 100%."
        case .heatProtection:
            content.title = "Heat Protection Active"
            content.body = "Charging paused due to high battery temperature."
        case .dischargeComplete:
            content.title = "Discharge Complete"
            content.body = "Battery has discharged to your charge limit."
        case .systemChargeLimitConflict:
            content.title = "System Charge Limit Active"
            content.body = "macOS Charge Limit is preventing charging. Lower it in System Settings > Battery."
        case .inhibitFailed:
            content.title = "Charging Control Failed"
            content.body = "Unable to stop charging. Try unplugging and re-plugging the charger."
        case .powerDisconnected:
            content.title = "Power Disconnected"
            content.body = "MacBook is now running on battery power."
        }
        content.sound = .default

        let request = UNNotificationRequest(
            identifier: "com.opendente.\(event.rawValue)",
            content: content,
            trigger: nil
        )
        UNUserNotificationCenter.current().add(request) { error in
            if let error {
                log.error("Failed to deliver notification: \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    func clearLastEvent() {
        lastEvent = nil
    }

    /// Sends a test notification and returns whether delivery was scheduled and current permission status.
    @discardableResult
    func sendTestNotification() async -> (success: Bool, status: UNAuthorizationStatus) {
        let center = UNUserNotificationCenter.current()
        let currentSettings = await center.notificationSettings()
        var status = currentSettings.authorizationStatus

        if status == .notDetermined {
            NSApp.setActivationPolicy(.regular)
            NSApp.activate(ignoringOtherApps: true)
            do {
                let granted = try await center.requestAuthorization(options: [.alert, .sound])
                status = granted ? .authorized : .denied
                log.info("Requested notification permission: \(granted ? "granted" : "denied", privacy: .public)")
            } catch {
                log.error("Notification permission error: \(error.localizedDescription, privacy: .public)")
            }
            NSApp.setActivationPolicy(.accessory)
        }

        guard status == .authorized else {
            log.warning("Cannot send test notification: authorization status is \(String(describing: status), privacy: .public)")
            return (false, status)
        }

        let content = UNMutableNotificationContent()
        content.title = "OpenDente Test"
        content.body = "Notifications are working properly!"
        content.sound = .default

        let request = UNNotificationRequest(
            identifier: "com.opendente.test.\(UUID().uuidString)",
            content: content,
            trigger: nil
        )

        do {
            try await center.add(request)
            log.info("Test notification delivered successfully")
            return (true, .authorized)
        } catch {
            log.error("Failed to deliver test notification: \(error.localizedDescription, privacy: .public)")
            return (false, .authorized)
        }
    }

    private func isEnabled(_ event: Event, settings: AppSettings) -> Bool {
        switch event {
        case .chargeLimitReached: return settings.notifyChargeLimitReached
        case .topUpComplete:      return settings.notifyTopUpComplete
        case .heatProtection:     return settings.notifyHeatProtection
        case .dischargeComplete:  return settings.notifyDischargeComplete
        case .systemChargeLimitConflict: return true  // always notify — important warning
        case .inhibitFailed:            return true  // always notify — safety critical
        case .powerDisconnected:        return settings.notifyPowerDisconnected
        }
    }
}
