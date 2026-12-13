import SwiftUI

struct JSON: @unchecked Sendable {
  private let value: Any
  init(_ value: Any = NSNull()) { self.value = value }
  subscript(_ name: String) -> JSON { JSON((value as? [String: Any])?[name] ?? NSNull()) }
  var list: [JSON] { (value as? [Any] ?? []).map(JSON.init) }
  var text: String { value as? String ?? "" }
  var number: Double? { (value as? NSNumber)?.doubleValue }
  var int: Int { value as? Int ?? 0 }
  var series: [Double] { list.suffix(60).map { $0.number ?? 0 } }
}

struct Failure: LocalizedError {
  let code: Int
  var errorDescription: String? { code == 401 ? "需要密钥" : "HTTP \(code)" }
}

final class API: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
  let base: URL
  private let key: String
  private static let session: URLSession = {
    let config = URLSessionConfiguration.ephemeral
    config.urlCache = nil
    config.httpShouldSetCookies = false
    return URLSession(configuration: config)
  }()
  init(_ url: URL, _ key: String) {
    base = url
    self.key = key
  }
  func urlSession(
    _ session: URLSession, task: URLSessionTask,
    willPerformHTTPRedirection response: HTTPURLResponse,
    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void
  ) {
    completionHandler(nil)
  }

  private func request(_ path: String, _ body: [String: Any]?) throws -> URLRequest {
    guard let url = URL(string: path, relativeTo: base) else { throw URLError(.badURL) }
    var r = URLRequest(
      url: url, cachePolicy: .reloadIgnoringLocalCacheData,
      timeoutInterval: 30)
    if !key.isEmpty { r.setValue("Bearer " + key, forHTTPHeaderField: "Authorization") }
    if let body {
      r.httpMethod = "POST"
      r.setValue("application/json", forHTTPHeaderField: "Content-Type")
      r.httpBody = try JSONSerialization.data(withJSONObject: body)
    }
    return r
  }

  private func check(_ response: URLResponse) throws {
    let code = (response as? HTTPURLResponse)?.statusCode ?? 0
    if !(200...299).contains(code) { throw Failure(code: code) }
  }

  func get(_ path: String, _ body: [String: Any]? = nil) async throws -> JSON {
    let (data, response) = try await Self.session.data(for: request(path, body), delegate: self)
    try check(response)
    return try JSON(JSONSerialization.jsonObject(with: data))
  }

  func streamState(handle: @MainActor (JSON) -> Void)
    async throws
  {
    let (bytes, response) = try await Self.session.bytes(
      for: request("api/state/stream", nil), delegate: self)
    defer { bytes.task.cancel() }
    try check(response)
    var lastFrame = ContinuousClock.now - .seconds(1)
    for try await line in bytes.lines where line.hasPrefix("data:") {
      try Task.checkCancellation()
      let now = ContinuousClock.now
      if now - lastFrame < .milliseconds(500) { continue }
      lastFrame = now
      let data = line.dropFirst(5).trimmingCharacters(in: .whitespaces)
      let event = try JSON(JSONSerialization.jsonObject(with: Data(data.utf8)))
      if let message = event["error"]["message"].text.nonempty {
        throw NSError(domain: "Basalt", code: 1, userInfo: [NSLocalizedDescriptionKey: message])
      }
      await handle(event)
    }
  }
}

@MainActor final class Console: ObservableObject {
  @Published var snapshot = JSON()
  @Published var status = "连接中"
  @Published var endpoint =
    UserDefaults.standard.string(forKey: "server") ?? "http://127.0.0.1:8080"
  @Published var api: API?
  @Published var keychainNotice = ""
  private var key = ""
  var hasKey: Bool { !key.isEmpty }
  var sample: Sample?
  var history: [Double] { snapshot["history"]["tok_s"].series }
  private var connection: Task<Void, Never>?

  init(autoConnect: Bool = true) {
    if autoConnect { connect(using: nil) }
  }

  static func address(_ string: String) -> URL? {
    var input = string.trimmingCharacters(in: .whitespacesAndNewlines)
    if !input.hasSuffix("/") { input += "/" }
    guard let url = URL(string: input), ["http", "https"].contains(url.scheme),
      let host = url.host, !host.isEmpty, url.user == nil, url.password == nil,
      url.query == nil, url.fragment == nil, (1...65535).contains(url.port ?? 80)
    else { return nil }
    return url
  }

  func connect() {
    connect(using: key.isEmpty ? nil : key)
  }

  func connect(using supplied: String?, remember: Bool = false) {
    guard let url = Self.address(endpoint) else {
      status = "地址无效"
      return
    }
    UserDefaults.standard.set(endpoint, forKey: "server")
    connection?.cancel()
    keychainNotice = ""
    key = supplied ?? ""
    api = API(url, key)
    sample = nil
    snapshot = JSON()
    status = "连接中"
    connection = Task {
      if supplied == nil {
        do {
          let saved = try await Keychain.shared.read(url)
          guard !Task.isCancelled else { return }
          if let saved {
            key = saved
            api = API(url, saved)
          }
        } catch {
          guard !Task.isCancelled else { return }
          keychainNotice = tr("钥匙串读取失败 · ", "Keychain read failed · ") + error.localizedDescription
        }
      }
      guard let client = api else { return }
      var needsSave = remember && !key.isEmpty
      var delay = 2
      while !Task.isCancelled {
        do {
          try await client.streamState { data in
            guard client === self.api else { return }
            self.update(data)
            if needsSave, !data["live"]["state"].text.isEmpty {
              needsSave = false
              let verified = self.key
              Task {
                do { try await Keychain.shared.save(verified, for: url) } catch {
                  if self.api === client {
                    self.keychainNotice =
                      tr("已连接，但钥匙串保存失败 · ", "Connected, but saving failed · ")
                      + error.localizedDescription
                  }
                }
              }
            }
            delay = 2
          }
          throw URLError(.networkConnectionLost)
        } catch {
          guard !Task.isCancelled else { return }
          sample = nil
          snapshot = JSON()
          status = (error as? Failure)?.localizedDescription ?? "离线"
          if (error as? Failure)?.code == 401 { return }
          try? await Task.sleep(for: .seconds(delay))
          delay = min(30, delay * 2)
        }
      }
    }
  }

  static func prefillRate(_ data: JSON) -> Double? {
    let live = data["live"]
    if live["state"].text == "reading", let speed = live["prefill_tok_s_mean"].number, speed > 0 {
      return speed
    }
    for r in data["requests"].list {
      let count = r["prompt_tokens"].int - r["reused"].int
      if count >= 512, let ms = r["prompt_ms"].number, ms > 0 { return Double(count) * 1000 / ms }
    }
    return nil
  }

  private func update(_ data: JSON) {
    let l = data["live"]
    let t = data["totals"]
    let slots = l["slots"]
    let model = data["models"].list.first { $0["status"]["value"].text == "loaded" }?["id"].text
    let last = data["requests"].list.first { $0["decode_tok_s"].number != nil }
    let s = Sample(
      model: model ?? data["engine"]["model"].text, state: l["state"].text,
      speed: (l["state"].text == "generating" ? l["tok_s"].number : nil)
        ?? last?["decode_tok_s"].number,
      prefill: Self.prefillRate(data), active: slots["active"].int,
      total: slots["total"].int, queued: l["queued"].int, requests: t["requests"].int,
      written: t["written"].int)
    sample = s
    if status != s.label { status = s.label }
    snapshot = data
  }

}
