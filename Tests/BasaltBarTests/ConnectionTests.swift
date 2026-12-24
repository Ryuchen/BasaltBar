import XCTest

@testable import BasaltBar

@MainActor private final class Recorder {
  weak var console: Console?
  var attempts = 0
  var delays: [Duration] = []
  var states: [ConnectionState] = []
  var models: [String?] = []

  func attempt() -> Int {
    attempts += 1
    return attempts
  }
  func paused(_ delay: Duration) {
    delays.append(delay)
    if let console { states.append(console.state) }
  }
  func recordModel() { models.append(console?.sample?.model) }
}

final class ConnectionTests: XCTestCase {
  private static func frame(_ model: String, state: String = "idle") -> JSON {
    JSON(["engine": ["model": model], "live": ["state": state]])
  }

  private static func lines(_ values: [String]) -> AsyncStream<String> {
    AsyncStream { continuation in
      for value in values { continuation.yield(value) }
      continuation.finish()
    }
  }

  @MainActor private func makeConsole(
    _ recorder: Recorder, stream: @escaping Console.StateStream
  ) throws -> Console {
    let id = UUID().uuidString
    let defaults = try XCTUnwrap(UserDefaults(suiteName: id))
    addTeardownBlock { UserDefaults.standard.removePersistentDomain(forName: id) }
    let console = Console(
      autoConnect: false, defaults: defaults, stream: stream,
      pause: { await recorder.paused($0) })
    recorder.console = console
    return console
  }

  @MainActor func testErrorWithinThrottleWindowIsReported() async {
    let start = ContinuousClock.now
    var times = [start, start + .milliseconds(100)]
    var frames = 0
    do {
      try await API.readEvents(
        Self.lines([
          #"data: {"live":{"state":"idle"}}"#, #"data: {"error":{"message":"engine crashed"}}"#,
        ]), now: { times.removeFirst() }, handle: { _ in frames += 1 })
      XCTFail("Expected the server error to be thrown")
    } catch {
      XCTAssertEqual(ConnectionState(error), .serverError("engine crashed"))
    }
    XCTAssertEqual(frames, 1)
  }

  @MainActor func testSnapshotsRemainThrottled() async throws {
    let start = ContinuousClock.now
    var times = [0, 100, 499, 500].map { start + .milliseconds($0) }
    var received: [Int] = []
    try await API.readEvents(
      Self.lines([
        #"data: {"id":1}"#, ": keep-alive", #"data: {"id":2}"#, #"data: {"id":3,"error":null}"#,
        #"data: {"id":4}"#,
      ]), now: { times.removeFirst() }, handle: { received.append($0["id"].int) })
    XCTAssertEqual(received, [1, 4])
  }

  @MainActor func testBackoffResetsAfterFrameAndStopsOnUnauthorized() async throws {
    let recorder = Recorder()
    let console = try makeConsole(recorder) { _, handle in
      switch await recorder.attempt() {
      case 7: await handle(Self.frame("example"))
      case 8: throw Failure(code: 401)
      default: throw URLError(.cannotConnectToHost)
      }
    }
    console.connect(using: "test")
    await console.connection?.value
    XCTAssertEqual(recorder.delays, [2, 4, 8, 16, 30, 30, 2].map { .seconds($0) })
    XCTAssertEqual(recorder.attempts, 8)
    XCTAssertEqual(console.state, .unauthorized)
    XCTAssertNil(console.sample)
  }

  @MainActor func testFailuresKeepTheirReasonWhileRetrying() async throws {
    let recorder = Recorder()
    let console = try makeConsole(recorder) { _, _ in
      switch await recorder.attempt() {
      case 1: throw ServerError(message: "engine crashed")
      case 2: throw Failure(code: 503)
      case 3: throw URLError(.timedOut)
      default: throw Failure(code: 401)
      }
    }
    console.connect(using: "test")
    await console.connection?.value
    XCTAssertEqual(recorder.states, [.serverError("engine crashed"), .httpError(503), .offline])
  }

  @MainActor func testStaleFramesAreIgnoredAfterSwitchingServers() async throws {
    let recorder = Recorder()
    let started = expectation(description: "old stream started")
    let console = try makeConsole(recorder) { api, handle in
      guard api.base.host == "old.example" else { throw Failure(code: 401) }
      started.fulfill()
      try? await Task.sleep(for: .seconds(60))
      await handle(Self.frame("stale"))
      await recorder.recordModel()
    }
    console.endpoint = "https://old.example"
    console.connect(using: "test")
    let old = console.connection
    await fulfillment(of: [started], timeout: 5)
    console.endpoint = "https://new.example"
    console.connect(using: "test")
    await old?.value
    await console.connection?.value
    XCTAssertEqual(recorder.models, [nil])
    XCTAssertEqual(console.state, .unauthorized)
  }

  func testKeyPromptDependsOnStateNotLanguage() {
    let prefs = Preferences.shared
    let previous = prefs.language
    defer { prefs.language = previous }
    for language in ["zh", "en"] {
      prefs.language = language
      XCTAssertTrue(ConnectionState.unauthorized.requiresKey)
      XCTAssertTrue(ConnectionState.connected(.locked).requiresKey)
      XCTAssertFalse(ConnectionState.offline.requiresKey)
      XCTAssertFalse(ConnectionState.connected(.idle).requiresKey)
    }
    XCTAssertEqual(ConnectionState.unauthorized.title, "API key required")
    XCTAssertEqual(EnginePhase("warming").title, "warming")
  }
}
