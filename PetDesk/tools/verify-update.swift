// Checks an update archive against the public key the app ships with (SUPublicEDKey).
// The release workflow runs it after generate_appcast: a signing key in CI that does not match the key
// in Info.plist would make every installed copy reject the update.
// Usage: swift tools/verify-update.swift <public-key-base64> <archive> <edSignature-base64>
import CryptoKit
import Foundation

let args = CommandLine.arguments
guard args.count == 4 else {
    FileHandle.standardError.write("usage: verify-update.swift <public-key> <archive> <signature>\n".data(using: .utf8)!)
    exit(2)
}
guard let keyData = Data(base64Encoded: args[1]), let key = try? Curve25519.Signing.PublicKey(rawRepresentation: keyData) else {
    FileHandle.standardError.write("SUPublicEDKey is not a valid EdDSA public key\n".data(using: .utf8)!)
    exit(1)
}
guard let signature = Data(base64Encoded: args[3]), let archive = FileManager.default.contents(atPath: args[2]) else {
    FileHandle.standardError.write("cannot read the archive or the signature\n".data(using: .utf8)!)
    exit(1)
}
if key.isValidSignature(signature, for: archive) {
    print("Signature matches SUPublicEDKey")
} else {
    FileHandle.standardError.write("The update is signed with a key other than SUPublicEDKey in Info.plist\n".data(using: .utf8)!)
    exit(1)
}
