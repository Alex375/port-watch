import Foundation
import SwiftUI

/// Checks GitHub Releases for new versions and handles the update process.
@MainActor
@Observable
final class UpdateChecker {
    static let shared = UpdateChecker()

    private let apiURL = URL(string: "https://api.github.com/repos/\(UpdateVerifier.repository)/releases/latest")!

    var latestVersion: String? = nil
    var updateAvailable: Bool = false
    var isChecking: Bool = false
    var isDownloading: Bool = false
    var downloadProgress: Double = 0
    /// Outcome of the last *check* for a new version.
    var error: String? = nil
    /// Why the last *installation* failed. Kept apart from `error` so a background check can't
    /// erase it: it stays until the user tries again.
    ///
    /// Also set at launch when the helper script had to give up: it reopens the app with
    /// `-updateInstallFailed YES`, which UserDefaults exposes for that launch only.
    var installError: String? = UserDefaults.standard.bool(forKey: "updateInstallFailed")
        ? "Update failed: the new version could not be copied. The previous version was kept." : nil

    var currentVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0"
    }

    private let checkInterval: TimeInterval = 7200 // 2 hours
    private var checkTask: Task<Void, Never>?

    private init() {
        startPeriodicChecks()
    }

    /// Start a background loop that checks for updates every 2 hours.
    func startPeriodicChecks() {
        guard checkTask == nil else { return }
        checkTask = Task { [weak self] in
            while !Task.isCancelled {
                await self?.checkForUpdate()
                try? await Task.sleep(for: .seconds(self?.checkInterval ?? 7200))
            }
        }
    }

    /// Cancel the periodic update check loop.
    func stopPeriodicChecks() {
        checkTask?.cancel()
        checkTask = nil
    }

    /// Check GitHub for a newer release. Called at launch + manually.
    func checkForUpdate() async {
        guard !isChecking else { return }
        isChecking = true
        error = nil

        defer { isChecking = false }

        do {
            var request = URLRequest(url: apiURL)
            request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
            request.timeoutInterval = 10

            let (data, response) = try await URLSession.shared.data(for: request)

            guard let http = response as? HTTPURLResponse else {
                error = "Invalid response"
                return
            }

            if http.statusCode == 404 {
                // No release yet
                latestVersion = nil
                updateAvailable = false
                return
            }

            guard http.statusCode == 200 else {
                error = "GitHub API error (HTTP \(http.statusCode))"
                return
            }

            guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let tagName = json["tag_name"] as? String else {
                error = "Failed to parse release info"
                return
            }

            guard let remoteVersion = UpdateVerifier.version(fromTag: tagName) else {
                error = "Ignored a release with an invalid version number (\(tagName))"
                updateAvailable = false
                return
            }
            latestVersion = remoteVersion
            updateAvailable = UpdateVerifier.isNewer(remote: remoteVersion, local: currentVersion)
        } catch {
            self.error = "Network error: \(error.localizedDescription)"
        }
    }

    /// Download, verify and install the update. Nothing is unpacked or executed before
    /// `UpdateVerifier` has accepted the archive's signature.
    func performUpdate() async {
        guard !isDownloading else { return }
        isDownloading = true
        downloadProgress = 0
        installError = nil

        defer { isDownloading = false }

        // Private (0700) working directory, removed by the helper script, or below on failure.
        let workDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("PortWatch-update-\(UUID().uuidString)", isDirectory: true)

        do {
            let currentApp = Bundle.main.bundleURL
            try Self.checkReplaceable(currentApp)

            // 1. Find the release and make sure it's worth downloading
            var request = URLRequest(url: apiURL)
            request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
            request.cachePolicy = .reloadIgnoringLocalCacheData
            let (data, response) = try await URLSession.shared.data(for: request)
            try Self.checkHTTPStatus(response)
            let release = try Self.parseRelease(data, currentVersion: currentVersion)

            // 2. Download the signature and the archive
            try FileManager.default.createDirectory(
                at: workDir, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700]
            )
            downloadProgress = 0.1
            let (signatureFile, signatureResponse) = try await URLSession.shared.data(from: release.signatureURL)
            try Self.checkHTTPStatus(signatureResponse)
            let (downloadedURL, archiveResponse) = try await URLSession.shared.download(from: release.archiveURL)
            try Self.checkHTTPStatus(archiveResponse)
            let archiveURL = workDir.appendingPathComponent(UpdateVerifier.archiveAssetName)
            try FileManager.default.moveItem(at: downloadedURL, to: archiveURL)
            downloadProgress = 0.6

            // 3. Verify, then unpack
            let version = release.version
            let newApp = try await Task.detached(priority: .userInitiated) {
                try UpdateVerifier.verifyAndExtract(
                    archiveURL: archiveURL, signatureFile: signatureFile, version: version, into: workDir
                )
            }.value
            downloadProgress = 1.0

            // 4. Hand over to the helper script and quit
            let helper = Process()
            helper.executableURL = URL(fileURLWithPath: "/bin/bash")
            helper.arguments = Self.installArguments(
                pid: ProcessInfo.processInfo.processIdentifier,
                newApp: newApp.path, currentApp: currentApp.path, workDir: workDir.path
            )
            try helper.run()

            NSApplication.shared.terminate(nil)
        } catch {
            try? FileManager.default.removeItem(at: workDir)
            installError = "Update failed: \(error.localizedDescription)"
        }
    }

    // MARK: - Update steps

    struct Release: Equatable {
        let version: String
        let archiveURL: URL
        let signatureURL: URL
    }

    enum UpdateError: LocalizedError, Equatable {
        case http(Int)
        case unreadableRelease
        case readOnlyLocation
        case notPermitted(String)

        var errorDescription: String? {
            switch self {
            case .http(let status): return "GitHub answered HTTP \(status)."
            case .unreadableRelease: return "the release information is unreadable."
            case .readOnlyLocation:
                return "PortWatch is running from a read-only location. Move it to Applications, reopen it and try again."
            case .notPermitted(let folder):
                return "this account may not replace PortWatch in \(folder). Update it from the account that installed it."
            }
        }
    }

    /// Read a `releases/latest` response. Throws unless it's a newer version that ships both
    /// the archive and its signature.
    nonisolated static func parseRelease(_ data: Data, currentVersion: String) throws -> Release {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let tag = json["tag_name"] as? String,
              let assets = json["assets"] as? [[String: Any]]
        else { throw UpdateError.unreadableRelease }

        guard let version = UpdateVerifier.version(fromTag: tag) else {
            throw UpdateVerifier.Failure.invalidVersion(tag)
        }
        guard UpdateVerifier.isNewer(remote: version, local: currentVersion) else {
            throw UpdateVerifier.Failure.notNewer(remote: version, local: currentVersion)
        }
        let names = Set(assets.compactMap { $0["name"] as? String })
        for name in [UpdateVerifier.archiveAssetName, UpdateVerifier.signatureAssetName] where !names.contains(name) {
            throw UpdateVerifier.Failure.missingAsset(name)
        }
        return Release(
            version: version,
            archiveURL: UpdateVerifier.downloadURL(tag: tag, asset: UpdateVerifier.archiveAssetName),
            signatureURL: UpdateVerifier.downloadURL(tag: tag, asset: UpdateVerifier.signatureAssetName)
        )
    }

    nonisolated private static func checkHTTPStatus(_ response: URLResponse) throws {
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200 else { throw UpdateError.http(status) }
    }

    /// Fail while the app can still report it, rather than in the helper script after quitting.
    /// Catches read-only locations, including Gatekeeper's translocated copies.
    nonisolated private static func checkReplaceable(_ app: URL) throws {
        let parent = app.deletingLastPathComponent()
        let isReadOnly = try? parent.resourceValues(forKeys: [.volumeIsReadOnlyKey]).volumeIsReadOnly
        guard isReadOnly != true, !app.path.contains("/AppTranslocation/") else {
            throw UpdateError.readOnlyLocation
        }
        guard FileManager.default.isWritableFile(atPath: parent.path),
              FileManager.default.isWritableFile(atPath: app.path)
        else { throw UpdateError.notPermitted(parent.path) }
    }

    /// Swaps the app once PortWatch has quit. The new version is first copied next to the current
    /// one, so the installed app is only ever touched by renames within its own folder: a failed
    /// copy (full disk, other volume) leaves it intact.
    ///
    /// Passed inline to bash with paths as positional arguments: nothing on disk to tamper with
    /// and no path is ever interpreted as shell code.
    nonisolated static let installScript = """
    pid="$1"; new_app="$2"; current_app="$3"; work_dir="$4"
    staged="$current_app.new"; previous="$current_app.old"; installed=no
    while kill -0 "$pid" 2>/dev/null; do sleep 0.5; done
    if rm -rf "$staged" "$previous" && cp -R "$new_app" "$staged" && mv "$current_app" "$previous"; then
        if mv "$staged" "$current_app"; then installed=yes; else mv "$previous" "$current_app"; fi
    fi
    if [ "$installed" = yes ]; then
        open "$current_app"
    else
        open "$current_app" --args -updateInstallFailed YES
    fi
    rm -rf "$staged" "$work_dir"
    [ -d "$current_app" ] && rm -rf "$previous"
    """

    nonisolated static func installArguments(
        pid: Int32, newApp: String, currentApp: String, workDir: String
    ) -> [String] {
        ["-c", installScript, "portwatch-update", "\(pid)", newApp, currentApp, workDir]
    }
}
