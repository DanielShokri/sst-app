// Prints the public half (SUPublicEDKey) of a Sparkle update key: a base64
// Ed25519 seed, read from standard input.
//   swift scripts/update-public-key.swift < sparkle.key
import CryptoKit
import Foundation

let secret = String(decoding: FileHandle.standardInput.readDataToEndOfFile(), as: UTF8.self)
guard let seed = Data(base64Encoded: secret.trimmingCharacters(in: .whitespacesAndNewlines)),
      let key = try? Curve25519.Signing.PrivateKey(rawRepresentation: seed) else {
    FileHandle.standardError.write(Data("not a base64 Ed25519 seed\n".utf8))
    exit(1)
}
print(key.publicKey.rawRepresentation.base64EncodedString())
