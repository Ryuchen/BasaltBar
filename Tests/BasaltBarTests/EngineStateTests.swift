import XCTest

@testable import BasaltBar

final class EngineStateTests: XCTestCase {
  func testServerStatesAreRecognized() {
    for state in [
      "idle", "reading", "generating", "loading", "starting", "unloaded", "asleep",
    ] {
      let phase = EnginePhase(state)
      XCTAssertNotEqual(phase, .unknown(state))
      XCTAssertNotEqual(phase.title, state)
    }
    XCTAssertEqual(EnginePhase("new_state").title, "new_state")
  }

  @MainActor func testImpossiblePrefillRatesAreSkipped() async {
    let impossible: [String: Any] = ["prompt_tokens": 197_798, "reused": 0, "prompt_ms": 9.1]
    let limit: [String: Any] = ["prompt_tokens": 2000, "reused": 0, "prompt_ms": 10]
    let normal: [String: Any] = ["prompt_tokens": 9000, "reused": 1000, "prompt_ms": 2000]
    XCTAssertNil(Console.prefillRate(JSON(["requests": [impossible]])))
    XCTAssertEqual(Console.prefillRate(JSON(["requests": [impossible, normal]])), 4000)
    XCTAssertEqual(Console.prefillRate(JSON(["requests": [limit, normal]])), 200_000)
  }
}
