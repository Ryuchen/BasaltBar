import SwiftUI
import XCTest

@testable import BasaltBar

final class BasaltBarTests: XCTestCase {
  func testExpertMapFollowsEngineBoundaries() {
    for total in [1, 37, 575, 576, 577, 4096, 65536, 107_374_182_400] {
      let count = min(576, total)
      for index in 0..<count {
        let expected = (index * total / count)..<((index + 1) * total / count)
        XCTAssertEqual(ExpertGrid.span(index, total: total, count: count), expected)
      }
    }
  }

  func testExpertHitTesting() {
    for height in [86, 243] {
      let grid = ExpertGrid(count: 576, size: CGSize(width: 408, height: height))
      XCTAssertEqual(grid.columns, height == 86 ? 48 : 36)
      for index in 0..<576 {
        XCTAssertEqual(grid.index(grid.center(index)), index)
      }
      XCTAssertNil(grid.index(CGPoint(x: -1, y: 1)))
    }
  }

  @MainActor func testServerAddress() async throws {
    let base = try XCTUnwrap(Console.address(" https://example.org:8443/basalt "))
    XCTAssertEqual(
      URL(string: "api/state/stream", relativeTo: base)?.absoluteString,
      "https://example.org:8443/basalt/api/state/stream")
    for invalid in [
      "file:///tmp", "https://a:b@example.org", "https://example.org?token=x",
      "https://example.org/#part", "http://example.org:99999",
    ] {
      XCTAssertNil(Console.address(invalid))
    }
  }

  @MainActor func testPrefillExcludesCachedTokens() async {
    let requests = [
      ["prompt_tokens": 1024, "reused": 513, "prompt_ms": 10],
      ["prompt_tokens": 1024, "reused": 512, "prompt_ms": 250],
    ]
    XCTAssertEqual(Console.prefillRate(JSON(["requests": requests])), 2048)
    let live: [String: Any] = ["state": "reading", "prefill_tok_s_mean": 1234.5]
    XCTAssertEqual(Console.prefillRate(JSON(["live": live, "requests": requests])), 1234.5)
    XCTAssertNil(Console.prefillRate(JSON()))
  }

  func testMenuReadout() {
    let sample = Sample(
      model: "Example", state: .generating, speed: 45.61, prefill: 2048,
      active: 1, total: 2, queued: 0, requests: 1, written: 48)
    XCTAssertEqual(sample.barText, "Prefill 2048 · Decode 45.6 tok/s")
  }
}

extension BasaltBarTests {
  func testRemoteCPU() throws {
    let payload =
      #"{"hardware_static":{"cpu_name":"AMD Ryzen 9 9950X 16-Core Processor","cores":16,"threads":32},"hardware":{"cpu":24.6}}"#
    let cpu = HostCPU(JSON(try JSONSerialization.jsonObject(with: Data(payload.utf8))))
    XCTAssertEqual(cpu.model, "AMD Ryzen 9 9950X")
    XCTAssertTrue(cpu.detail.hasSuffix("16 核 · 32 线程"))
    XCTAssertEqual(cpu.load, "25%")
    XCTAssertEqual(HostCPU(JSON()).load, "–")
    XCTAssertEqual(HostCPU(JSON(["hardware": ["cpu": 0]])).load, "0%")
  }

  func testMemoryBytesAndMissingReadings() {
    let reading = MemoryReading(JSON(1536 << 20), JSON(1024 << 30))
    XCTAssertEqual(reading.label, "1.5 / 1024.0 GiB")
    XCTAssertEqual(reading.fraction, 1.5 / 1024)
    XCTAssertTrue(reading.detail.contains("1022.5 GiB"))
    XCTAssertNil(MemoryReading(JSON(1), JSON()).fraction)
    XCTAssertNil(MemoryReading(JSON(1), JSON(0)).fraction)
    XCTAssertNil(MemoryReading(JSON(), JSON(100)).fraction)
    XCTAssertNil(MemoryReading(JSON(101), JSON(100)).fraction)
    XCTAssertEqual(MemoryReading(JSON(0), JSON(100)).fraction, 0)
  }
}

extension BasaltBarTests {
  func testSettingsPersistence() throws {
    let id = UUID().uuidString
    let store = try XCTUnwrap(UserDefaults(suiteName: id))
    defer { store.removePersistentDomain(forName: id) }
    let settings = Preferences(defaults: store)
    XCTAssertFalse(settings.english)
    settings.language = "en"
    settings.appearance = "dark"
    settings.accent = "mint"
    let restored = Preferences(defaults: store)
    XCTAssertTrue(restored.english)
    XCTAssertEqual(restored.appearance, "dark")
    XCTAssertEqual(restored.tint, .teal)
  }

  @MainActor func testSettingsFitsPanel() {
    let console = Console(autoConnect: false)
    console.endpoint = "https://basalt.example.com"
    let prefs = Preferences.shared
    let previous = prefs.language
    defer { prefs.language = previous }
    for language in ["zh", "en"] {
      prefs.language = language
      let view = Connection(c: console, busy: false, control: { _ in }, dismiss: {})
        .font(.mi(12, .medium)).frame(width: 436).fixedSize(horizontal: false, vertical: true)
      let host = NSHostingView(rootView: view)
      let size = host.fittingSize
      print("Settings", language, size)
      XCTAssertGreaterThan(size.height, 300)
      XCTAssertLessThanOrEqual(size.height, 550)
    }
  }
}
