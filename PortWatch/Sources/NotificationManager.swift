import Foundation
import UserNotifications

/// Manages macOS notifications for PortWatch. Notifications are off by default.
@MainActor
final class NotificationManager: Sendable {
    static let shared = NotificationManager()

    private init() {}

    /// Request notification permission from the system.
    func requestPermission() {
        Task {
            _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
        }
    }

    /// Send a notification for a newly detected port.
    func notifyNewPort(port: UInt16, processName: String, projectName: String) {
        let content = UNMutableNotificationContent()
        content.title = L10n.text("notification.newPort.title")
        if projectName != "Other" {
            content.body = L10n.text("notification.newPort.bodyWithProject", [
                "port": "\(port)",
                "process": processName,
                "project": projectName,
            ])
        } else {
            content.body = L10n.text("notification.newPort.body", [
                "port": "\(port)",
                "process": processName,
            ])
        }
        content.sound = .default

        let request = UNNotificationRequest(
            identifier: "new-port-\(port)-\(Date().timeIntervalSince1970)",
            content: content,
            trigger: nil
        )
        UNUserNotificationCenter.current().add(request)
    }

    /// Send a notification for a port conflict (multiple PIDs on same port).
    func notifyPortConflict(port: UInt16, processNames: [String]) {
        let content = UNMutableNotificationContent()
        content.title = L10n.text("notification.conflict.title", ["port": "\(port)"])
        content.body = L10n.text("notification.conflict.body", ["processes": processNames.joined(separator: ", ")])
        content.sound = .default

        let request = UNNotificationRequest(
            identifier: "conflict-\(port)-\(Date().timeIntervalSince1970)",
            content: content,
            trigger: nil
        )
        UNUserNotificationCenter.current().add(request)
    }
}
