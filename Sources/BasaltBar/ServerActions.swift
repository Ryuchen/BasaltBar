import SwiftUI

enum ModelAction {
  case load(String)
  case unload(String)
}

@MainActor final class Submission: ObservableObject {
  @Published private(set) var running = false

  @discardableResult func run(
    _ work: @escaping @MainActor () async throws -> Void,
    failed: @escaping @MainActor (String) -> Void
  ) -> Task<Void, Never>? {
    guard !running else { return nil }
    running = true
    return Task {
      defer { running = false }
      do { try await work() } catch { failed(error.localizedDescription) }
    }
  }
}

struct PriceForm {
  static let keys = [
    "cost_input_per_million", "cost_output_per_million", "cost_cache_write_per_million",
    "cost_cache_hit_per_million",
  ]
  var values: [Double?]
  private let original: [Double?]

  init(_ totals: JSON = JSON()) {
    original = Self.keys.map { totals[$0].number }
    values = original
  }

  var valid: Bool { !values.contains { ($0 ?? 0) < 0 } }

  // The server reports an unset cache price as the input price. Sending it back unedited would
  // pin it, so only edits are sent. A cleared field is nil, which unsets the price.
  var changes: [String: Double?] {
    var result: [String: Double?] = [:]
    for (i, key) in Self.keys.enumerated() where values[i] != original[i] {
      result.updateValue(values[i], forKey: key)
    }
    return result
  }
}
