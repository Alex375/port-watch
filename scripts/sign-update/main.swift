// Release signing tool. Compiled together with the app's own UpdateVerifier so a signature is
// checked by the exact code users run:
//
//   swiftc PortWatch/Sources/UpdateVerifier.swift scripts/sign-update/main.swift -o sign-update
//
//   sign-update sign <PortWatch.zip> <version>   writes <PortWatch.zip>.sig
//                                                (private key in $UPDATE_SIGNING_KEY; while
//                                                rotating, one key per line signs with each)
//   sign-update keygen                           prints a new private key, base64
//   sign-update public-key                       prints the public key(s) of $UPDATE_SIGNING_KEY

import CryptoKit
import Foundation

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data("sign-update: \(message)\n".utf8))
    exit(1)
}

func privateKeys() -> [Curve25519.Signing.PrivateKey] {
    let lines = (ProcessInfo.processInfo.environment["UPDATE_SIGNING_KEY"] ?? "")
        .split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    guard !lines.isEmpty else { fail("UPDATE_SIGNING_KEY is not set") }
    return lines.map { line in
        guard let raw = Data(base64Encoded: line),
              let key = try? Curve25519.Signing.PrivateKey(rawRepresentation: raw)
        else { fail("UPDATE_SIGNING_KEY is not a base64 Ed25519 private key") }
        return key
    }
}

func sign(archivePath: String, version: String) throws {
    guard UpdateVerifier.version(fromTag: version) == version else { fail("invalid version \(version)") }
    let archiveURL = URL(fileURLWithPath: archivePath)
    let message = UpdateVerifier.signedMessage(version: version, archive: try Data(contentsOf: archiveURL))
    let signatures = try privateKeys().map { try $0.signature(for: message).base64EncodedString() + "\n" }
    let signatureFile = Data(signatures.joined().utf8)

    // Run the client's full check before writing anything: a wrong key, or an archive that isn't
    // PortWatch at this version, must stop the release instead of reaching users.
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent("sign-update-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    _ = try UpdateVerifier.verifyAndExtract(
        archiveURL: archiveURL, signatureFile: signatureFile, version: version, into: directory
    )

    let output = URL(fileURLWithPath: archivePath + ".sig")
    try signatureFile.write(to: output)
    print("Signed \(archiveURL.lastPathComponent) for v\(version) → \(output.lastPathComponent)")
}

let arguments = Array(CommandLine.arguments.dropFirst())
switch (arguments.first, arguments.count) {
case ("sign", 3):
    do { try sign(archivePath: arguments[1], version: arguments[2]) } catch { fail(error.localizedDescription) }
case ("keygen", 1):
    print(Curve25519.Signing.PrivateKey().rawRepresentation.base64EncodedString())
case ("public-key", 1):
    privateKeys().forEach { print($0.publicKey.rawRepresentation.base64EncodedString()) }
default:
    fail("usage: sign-update sign <archive> <version> | keygen | public-key")
}
