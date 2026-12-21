import CryptoKit
import Foundation

/// Decides whether a downloaded update may be installed.
///
/// A release is trusted only if it carries an Ed25519 signature made with PortWatch's private
/// key, which lives in the GitHub `release` environment (readable by workflows running on `main`
/// only). Being served by GitHub is not enough: anyone able to publish a release could otherwise
/// push code to every install.
///
/// The signature covers the version *and* the archive's SHA-256, so an old signed archive can't be
/// replayed under a newer version number.
///
/// Depends on Foundation + CryptoKit only: `scripts/sign-update/main.swift` compiles this file so
/// the release workflow checks each signature with the exact code users run.
enum UpdateVerifier {
    /// Base64 raw Ed25519 public keys allowed to sign updates. Empty means every update is refused.
    static let trustedPublicKeys: [String] = []

    static let repository = "Alex375/port-watch"
    static let bundleIdentifier = "com.portwatch.app"
    static let appName = "PortWatch.app"
    static let archiveAssetName = "PortWatch.zip"
    static let signatureAssetName = "PortWatch.zip.sig"

    /// Upper bound on the archive size (the real one is ~3 MB), checked before loading it.
    static let maxArchiveBytes = 200 * 1024 * 1024

    enum Failure: LocalizedError, Equatable {
        case noTrustedKey
        case invalidVersion(String)
        case notNewer(remote: String, local: String)
        case missingAsset(String)
        case archiveTooLarge
        case malformedSignature
        case untrustedSignature
        case unzipFailed(String)
        case unexpectedContents(String)
        case requiresNewerSystem(String)

        var errorDescription: String? {
            switch self {
            case .noTrustedKey:
                return "this build has no update-signing key, so updates can't be verified. Nothing was installed."
            case .invalidVersion(let version):
                return "the release has an invalid version number (\(version)). Nothing was installed."
            case .notNewer(let remote, let local):
                return "v\(remote) is not newer than the installed v\(local). Nothing was installed."
            case .missingAsset(let name):
                return "the release has no \(name), so it can't be verified. Nothing was installed."
            case .archiveTooLarge:
                return "the archive is abnormally large. Nothing was installed."
            case .malformedSignature:
                return "the signature file is unreadable. Nothing was installed."
            case .untrustedSignature:
                return "the signature doesn't match — this file was not published by PortWatch. Nothing was installed."
            case .unzipFailed(let detail):
                return "the archive could not be unpacked (\(detail)). Nothing was installed."
            case .unexpectedContents(let detail):
                return "the archive doesn't contain the expected app (\(detail)). Nothing was installed."
            case .requiresNewerSystem(let minimum):
                return "this version needs macOS \(minimum) or later. Nothing was installed."
            }
        }
    }

    // MARK: - Versions

    /// `"v2.7.0"` / `"2.7.0"` → `"2.7.0"`. Returns nil for anything but 2 to 4 plain numbers, so a
    /// tag can safely be used in a URL and in the signed message.
    static func version(fromTag tag: String) -> String? {
        let version = tag.hasPrefix("v") ? String(tag.dropFirst()) : tag
        let parts = version.split(separator: ".", omittingEmptySubsequences: false)
        guard (2...4).contains(parts.count),
              parts.allSatisfy({ (1...6).contains($0.count) && $0.allSatisfy { $0.isASCII && $0.isNumber } })
        else { return nil }
        return version
    }

    /// True if `remote` is strictly newer than `local`. Missing components count as 0.
    static func isNewer(remote: String, local: String) -> Bool {
        let r = remote.split(separator: ".").map { Int($0) ?? 0 }
        let l = local.split(separator: ".").map { Int($0) ?? 0 }
        for i in 0..<max(r.count, l.count) {
            let rv = i < r.count ? r[i] : 0
            let lv = i < l.count ? l[i] : 0
            if rv != lv { return rv > lv }
        }
        return false
    }

    // MARK: - Download location

    /// Built from constants rather than read from the API response, so a release can't point
    /// the updater at another repository or host. `tag` must have passed `version(fromTag:)`.
    static func downloadURL(tag: String, asset: String) -> URL {
        URL(string: "https://github.com/\(repository)/releases/download/\(tag)/\(asset)")!
    }

    // MARK: - Signature

    /// The exact bytes that get signed.
    static func signedMessage(version: String, archive: Data) -> Data {
        let digest = SHA256.hash(data: archive).map { String(format: "%02x", $0) }.joined()
        return Data("PortWatch update v1\nversion: \(version)\nsha256: \(digest)\n".utf8)
    }

    /// Throws unless `signatureFile` holds a signature of this archive *for this version* by one of
    /// `trustedKeys`. The file has one base64 signature per line: during a key rotation, releases
    /// signed with both keys stay installable by clients that only know the old one.
    static func verify(
        archive: Data,
        signatureFile: Data,
        version: String,
        trustedKeys: [String] = trustedPublicKeys
    ) throws {
        let keys = trustedKeys.compactMap { Data(base64Encoded: $0) }
            .compactMap { try? Curve25519.Signing.PublicKey(rawRepresentation: $0) }
        guard !keys.isEmpty else { throw Failure.noTrustedKey }

        guard signatureFile.count <= 1024,
              let text = String(data: signatureFile, encoding: .utf8)
        else { throw Failure.malformedSignature }
        let signatures = text.split(whereSeparator: \.isNewline)
            .compactMap { Data(base64Encoded: $0.trimmingCharacters(in: .whitespaces)) }
            .filter { $0.count == 64 }
        guard !signatures.isEmpty else { throw Failure.malformedSignature }

        let message = signedMessage(version: version, archive: archive)
        guard keys.contains(where: { key in signatures.contains { key.isValidSignature($0, for: message) } }) else {
            throw Failure.untrustedSignature
        }
    }

    // MARK: - Verified extraction

    /// Verifies `archiveURL`, and only then unpacks it into `directory`. Returns the new app,
    /// guaranteed to be PortWatch at exactly `version`. Blocking — call off the main actor.
    static func verifyAndExtract(
        archiveURL: URL,
        signatureFile: Data,
        version: String,
        into directory: URL,
        trustedKeys: [String] = trustedPublicKeys
    ) throws -> URL {
        let size = try archiveURL.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
        guard size <= maxArchiveBytes else { throw Failure.archiveTooLarge }

        let archive = try Data(contentsOf: archiveURL)
        try verify(archive: archive, signatureFile: signatureFile, version: version, trustedKeys: trustedKeys)

        try unzip(archiveURL, into: directory)

        let app = directory.appendingPathComponent(appName, isDirectory: true)
        let values = try? app.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
        guard values?.isDirectory == true, values?.isSymbolicLink != true else {
            throw Failure.unexpectedContents("no \(appName)")
        }
        let plistURL = app.appendingPathComponent("Contents/Info.plist")
        guard let plistData = try? Data(contentsOf: plistURL),
              let plist = try? PropertyListSerialization.propertyList(from: plistData, format: nil) as? [String: Any]
        else { throw Failure.unexpectedContents("unreadable Info.plist") }

        let foundID = plist["CFBundleIdentifier"] as? String ?? "none"
        guard foundID == bundleIdentifier else {
            throw Failure.unexpectedContents("bundle identifier \(foundID)")
        }
        let foundVersion = plist["CFBundleShortVersionString"] as? String ?? "none"
        guard foundVersion == version else {
            throw Failure.unexpectedContents("version \(foundVersion) instead of \(version)")
        }
        // Otherwise the working app would be replaced by one that can't start.
        if let minimum = plist["LSMinimumSystemVersion"] as? String, !isSystem(atLeast: minimum) {
            throw Failure.requiresNewerSystem(minimum)
        }
        return app
    }

    private static func isSystem(atLeast minimum: String) -> Bool {
        let parts = minimum.split(separator: ".").map { Int($0) ?? 0 } + [0, 0, 0]
        return ProcessInfo.processInfo.isOperatingSystemAtLeast(
            OperatingSystemVersion(majorVersion: parts[0], minorVersion: parts[1], patchVersion: parts[2])
        )
    }

    private static func unzip(_ archive: URL, into directory: URL) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/unzip")
        process.arguments = ["-q", "-o", archive.path, "-d", directory.path]
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice
        let stderr = Pipe()
        process.standardError = stderr
        try process.run()
        // Drain before waiting: a full pipe buffer would block unzip forever.
        let detail = stderr.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            let message = String(data: detail, encoding: .utf8)?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            throw Failure.unzipFailed(message.isEmpty ? "unzip status \(process.terminationStatus)" : message)
        }
    }
}
