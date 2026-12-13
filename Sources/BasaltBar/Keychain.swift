import CryptoKit
import Foundation
import Security

actor Keychain {
  static let shared = Keychain()
  private let service: String

  init(service: String = "local.basalt.BasaltBar.api-key") {
    self.service = service
  }

  private func query(_ server: URL) -> [CFString: Any] {
    // Keep case-sensitive proxy paths distinct even with case-insensitive keychain matching.
    let account = SHA256.hash(data: Data(server.absoluteString.utf8)).map {
      String(format: "%02x", $0)
    }.joined()
    return [
      kSecClass: kSecClassGenericPassword, kSecAttrService: service, kSecAttrAccount: account,
    ]
  }

  private struct KeychainError: LocalizedError {
    let code: OSStatus
    var errorDescription: String? {
      SecCopyErrorMessageString(code, nil) as String? ?? "OSStatus \(code)"
    }
  }

  func contains(_ server: URL) throws -> Bool {
    let status = SecItemCopyMatching(query(server) as CFDictionary, nil)
    if status == errSecItemNotFound { return false }
    guard status == errSecSuccess else { throw KeychainError(code: status) }
    return true
  }

  func read(_ server: URL) throws -> String? {
    var item = query(server)
    item[kSecReturnData] = true
    item[kSecMatchLimit] = kSecMatchLimitOne
    var result: CFTypeRef?
    let status = SecItemCopyMatching(item as CFDictionary, &result)
    if status == errSecItemNotFound { return nil }
    guard status == errSecSuccess else { throw KeychainError(code: status) }
    guard let data = result as? Data, let key = String(data: data, encoding: .utf8), !key.isEmpty
    else {
      throw KeychainError(code: errSecDecode)
    }
    return key
  }

  func save(_ key: String, for server: URL) throws {
    let match = query(server)
    let changes: [CFString: Any] = [
      kSecValueData: Data(key.utf8), kSecAttrLabel: "BasaltBar · " + server.absoluteString,
    ]
    var status = SecItemAdd(match.merging(changes) { _, new in new } as CFDictionary, nil)
    if status == errSecDuplicateItem {
      status = SecItemUpdate(match as CFDictionary, changes as CFDictionary)
    }
    guard status == errSecSuccess else { throw KeychainError(code: status) }
  }

  func remove(_ server: URL) throws {
    let status = SecItemDelete(query(server) as CFDictionary)
    guard status == errSecSuccess || status == errSecItemNotFound else {
      throw KeychainError(code: status)
    }
  }
}
