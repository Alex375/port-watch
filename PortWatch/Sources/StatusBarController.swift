import AppKit
import Observation
import SwiftUI

/// Keeps one persistent, stably named AppKit status item and hosts the SwiftUI UI in a popover.
/// Thaw identifies menu bar items by bundle ID plus a fixed name on macOS 27. SwiftUI's
/// MenuBarExtra publishes a changing SF Symbol title instead of a stable autosave name.
@MainActor
final class StatusBarController: NSObject {
    nonisolated static let statusItemName = "com.portwatch.app.menuItem"

    private static let showRequestNotification = Notification.Name("com.portwatch.app.showPopover")

    private var statusItem: NSStatusItem?
    private var popover: NSPopover?
    private var monitor: PortMonitor?
    private var updater: UpdateChecker?

    func start() {
        guard claimPrimaryInstance() else {
            NSApp.terminate(nil)
            return
        }
        configureStatusItem()
        DistributedNotificationCenter.default().addObserver(
            self,
            selector: #selector(handleShowRequest(_:)),
            name: Self.showRequestNotification,
            object: nil
        )
        // `NSPopover.behavior = .transient` normally closes on outside clicks, but when
        // the app merely loses active/key status (another app takes focus, a panel or
        // the menu bar manager is dismissed) the popover can remain on screen. Close
        // it explicitly whenever PortWatch is no longer the active app.
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleApplicationResignActive(_:)),
            name: NSApplication.didResignActiveNotification,
            object: nil
        )
        // Let the run loop answer Thaw's launch-time Accessibility scan before starting services.
        Task { @MainActor [weak self] in
            self?.startServicesIfNeeded()
        }
    }

    private func claimPrimaryInstance() -> Bool {
        guard let bundleID = Bundle.main.bundleIdentifier else { return true }
        let currentPID = NSRunningApplication.current.processIdentifier
        // A just-terminated instance can linger in NSRunningApplication through a short
        // grace window; re-check so a relaunch right after quitting isn't misread as
        // a duplicate and silently self-terminated.
        var otherInstances: [NSRunningApplication] = []
        for _ in 0..<5 {
            otherInstances = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
                .filter { !$0.isTerminated && $0.processIdentifier != currentPID }
            if otherInstances.isEmpty { return true }
            Thread.sleep(forTimeInterval: 0.15)
        }
        guard let other = otherInstances.first else { return true }
        DistributedNotificationCenter.default().postNotificationName(
            Self.showRequestNotification,
            object: nil,
            userInfo: nil,
            deliverImmediately: true
        )
        _ = other.activate(options: [])
        // Give the primary instance one run-loop turn to receive the handoff before this copy exits.
        RunLoop.current.run(until: Date().addingTimeInterval(0.25))
        return false
    }

    private func configureStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.autosaveName = Self.statusItemName

        guard let button = item.button else { return }
        button.imagePosition = .imageOnly
        button.imageScaling = .scaleProportionallyDown
        button.title = ""
        button.target = self
        button.action = #selector(togglePopover(_:))
        button.sendAction(on: [.leftMouseUp])
        button.setAccessibilityIdentifier(Self.statusItemName)
        button.setAccessibilityLabel("PortWatch")
        button.toolTip = "PortWatch"

        statusItem = item
        updateStatusItemIcon()
        item.isVisible = true
    }

    private func startServicesIfNeeded() {
        guard monitor == nil else { return }
        let updater = UpdateChecker.shared
        self.updater = updater
        let monitor = PortMonitor()
        self.monitor = monitor
        updateStatusItemIcon()
        observeStatusItemInputs(monitor: monitor, updater: updater)
    }

    @objc private func togglePopover(_ sender: Any?) {
        if popover?.isShown == true {
            popover?.performClose(sender)
        } else {
            showPopover()
        }
    }

    @objc private func handleShowRequest(_ notification: Notification) {
        showPopover()
    }

    @objc private func handleApplicationResignActive(_ notification: Notification) {
        // Defer one run-loop turn: a click on our own status item briefly changes
        // activation as well, and `togglePopover` must be allowed to handle that click.
        DispatchQueue.main.async { [weak self] in
            guard let self, let popover = self.popover, popover.isShown else { return }
            if self.statusItem?.button?.window?.isKeyWindow != true {
                popover.performClose(nil)
            }
        }
    }

    private func showPopover() {
        startServicesIfNeeded()
        guard let button = statusItem?.button, let monitor else { return }
        if popover == nil {
            let popover = NSPopover()
            popover.behavior = .transient
            popover.animates = true
            let rootView = MenuContentView(monitor: monitor).frame(width: 420)
            let controller = NSHostingController(rootView: rootView)
            controller.sizingOptions = [.preferredContentSize]
            popover.contentViewController = controller
            self.popover = popover
        }
        guard let popover, !popover.isShown else { return }
        NSApp.activate(ignoringOtherApps: true)
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        popover.contentViewController?.view.window?.makeKey()
    }

    private func updateStatusItemIcon() {
        let symbolName = PortWatchApp.menuBarIcon(
            projectPortCount: monitor?.projectPortCount ?? 0,
            hasZombie: monitor?.hasZombie ?? false,
            updateAvailable: updater?.updateAvailable ?? false
        )
        let configuration = NSImage.SymbolConfiguration(pointSize: 15, weight: .regular)
        guard let image = NSImage(systemSymbolName: symbolName, accessibilityDescription: nil)?
            .withSymbolConfiguration(configuration) else { return }
        image.isTemplate = true
        statusItem?.button?.image = image
    }

    private func observeStatusItemInputs(monitor: PortMonitor, updater: UpdateChecker) {
        withObservationTracking {
            _ = monitor.projectPortCount
            _ = monitor.hasZombie
            _ = updater.updateAvailable
        } onChange: { [weak self] in
            Task { @MainActor [weak self] in
                guard let self, let monitor = self.monitor, let updater = self.updater else { return }
                self.updateStatusItemIcon()
                self.observeStatusItemInputs(monitor: monitor, updater: updater)
            }
        }
    }
}

enum SingleInstancePolicy {
    nonisolated static func hasOtherInstance(currentPID: pid_t, runningPIDs: [pid_t]) -> Bool {
        runningPIDs.contains { $0 > 0 && $0 != currentPID }
    }
}
