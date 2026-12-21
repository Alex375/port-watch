import Foundation
import Observation
import ServiceManagement

/// Controls the system login item for the main app via `SMAppService`.
///
/// When enabled, macOS launches PortWatch after login like any other app. PortWatch is
/// already an `LSUIElement` agent: it creates only its status item and starts scanning
/// in the background — no Dock icon, no popover, no activation and no sound.
@MainActor
@Observable
final class LoginItemController {
    static let shared = LoginItemController()

    private(set) var isEnabled: Bool = false
    /// macOS accepted registration but the user still has to allow it in System Settings.
    private(set) var requiresApproval: Bool = false
    var errorMessage: String?

    @ObservationIgnored private let service: SMAppService

    init(service: SMAppService = .mainApp) {
        self.service = service
        refresh()
    }

    func refresh() {
        let status = service.status
        isEnabled = status == .enabled
        requiresApproval = status == .requiresApproval
    }

    /// Register or unregister the main app as a login item. On failure the published
    /// state is re-read from the system so the toggle never shows an untrue state.
    func setEnabled(_ enabled: Bool) {
        errorMessage = nil
        do {
            if enabled {
                if service.status != .enabled {
                    try service.register()
                }
            } else {
                if service.status != .notRegistered {
                    try service.unregister()
                }
            }
        } catch {
            errorMessage = error.localizedDescription
        }
        refresh()
    }

    /// Best-effort removal for "Reset to defaults" and uninstall; never throws or alerts.
    func disableSilently() {
        if service.status == .enabled || service.status == .requiresApproval {
            try? service.unregister()
        }
        refresh()
    }
}
