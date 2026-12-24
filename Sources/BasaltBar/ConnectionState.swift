import Foundation

enum EnginePhase: Equatable {
  case idle, reading, generating, loading, offline, locked, connecting
  case unknown(String)

  init(_ raw: String) {
    switch raw {
    case "idle": self = .idle
    case "reading": self = .reading
    case "generating": self = .generating
    case "loading": self = .loading
    case "offline": self = .offline
    case "locked": self = .locked
    case "connecting": self = .connecting
    default: self = .unknown(raw)
    }
  }

  var title: String {
    switch self {
    case .idle: tr("空闲", "Idle")
    case .reading: tr("预填充", "Prefill")
    case .generating: tr("生成中", "Decoding")
    case .loading: tr("加载中", "Loading")
    case .offline: tr("离线", "Offline")
    case .locked: tr("需要密钥", "API key required")
    case .connecting: tr("连接中", "Connecting")
    case .unknown(let raw): raw
    }
  }
}

enum ConnectionState: Equatable {
  case connecting, invalidAddress, unauthorized, offline
  case httpError(Int)
  case serverError(String)
  case connected(EnginePhase)

  init(_ error: Error) {
    switch error {
    case let failure as Failure:
      self = failure.code == 401 ? .unauthorized : .httpError(failure.code)
    case let failure as ServerError:
      self = .serverError(failure.message)
    default:
      self = .offline
    }
  }

  var requiresKey: Bool { self == .unauthorized || self == .connected(.locked) }

  var title: String {
    switch self {
    case .connecting: tr("连接中", "Connecting")
    case .invalidAddress: tr("地址无效", "Invalid URL")
    case .unauthorized: tr("需要密钥", "API key required")
    case .offline: tr("离线", "Offline")
    case .httpError(let code): "HTTP \(code)"
    case .serverError: tr("服务器错误", "Server error")
    case .connected(let phase): phase.title
    }
  }

  var detail: String? {
    if case .serverError(let message) = self { return message }
    return nil
  }
}
