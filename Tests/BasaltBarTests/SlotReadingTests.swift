import XCTest

@testable import BasaltBar

final class SlotReadingTests: XCTestCase {
  private func json(_ text: String) throws -> JSON {
    JSON(try JSONSerialization.jsonObject(with: Data(text.utf8)))
  }

  private func reading(
    _ slot: String, requests: String = "[]", history: String = "[]"
  ) throws -> SlotReading {
    SlotReading(
      try json(slot), requests: try json(requests).list, history: try json(history).list)
  }

  func testRequestsWithoutSlotAreNotAttributedToSlotZero() throws {
    let unassigned = #"{"path":"/rejected","output_tokens":1},{"slot":null,"path":"/null"}"#
    XCTAssertEqual(try reading(#"{"id":0}"#, requests: "[\(unassigned)]").path, "")
    let slot = try reading(
      #"{"id":0}"#, requests: #"[\#(unassigned),{"slot":0,"path":"/v1/messages"}]"#)
    XCTAssertEqual(slot.path, "/v1/messages")
  }

  func testMissingSlotIDDoesNotBorrowSlotZeroData() throws {
    let slot = try reading("{}", requests: #"[{"slot":0,"path":"/a"}]"#, history: "[[5]]")
    XCTAssertNil(slot.id)
    XCTAssertEqual(slot.path, "")
    XCTAssertEqual(slot.series, [])
  }

  func testZeroAndMissingValuesStayDistinct() throws {
    let zero = try reading(
      #"{"id":1}"#, requests: #"[{"slot":1,"prompt_tokens":100,"reused":0,"output_tokens":0}]"#)
    XCTAssertEqual(zero.cacheHit, 0)
    XCTAssertEqual(zero.readTokens, 100)
    XCTAssertEqual(zero.outputTokens, 0)
    let missing = try reading(
      #"{"id":1}"#, requests: #"[{"slot":1,"prompt_tokens":100,"reused":null}]"#)
    XCTAssertNil(missing.cacheHit)
    XCTAssertNil(missing.readTokens)
    XCTAssertNil(missing.outputTokens)
    XCTAssertNil(missing.contextFraction)
  }

  func testRunningSlotUsesLiveValues() throws {
    let slot = try reading(
      #"{"id":0,"is_processing":true,"state":"decoding","tok_s":42.5,"generated":7,"max_tokens":64,"prompt_tokens":10,"reused":20,"started":100,"path":"/live"}"#,
      requests: #"[{"slot":0,"path":"/old","output_tokens":900,"decode_tok_s":9}]"#)
    XCTAssertTrue(slot.running)
    XCTAssertEqual(slot.path, "/live")
    XCTAssertEqual(slot.decodeRate, 42.5)
    XCTAssertEqual(slot.outputTokens, 7)
    XCTAssertEqual(slot.outputLimit, 64)
    XCTAssertEqual(slot.cachedTokens, 10)
    XCTAssertEqual(slot.elapsed(at: Date(timeIntervalSince1970: 103)), 3)
    XCTAssertEqual(slot.elapsed(at: Date(timeIntervalSince1970: 90)), 0)
  }

  func testIdleSlotFallsBackToLastRequestThenHistory() throws {
    let idle = #"{"id":1,"is_processing":false,"state":"idle","tok_s":0,"max_tokens":64}"#
    let history = "[[1],[0,10,null,20]]"
    let last = try reading(
      idle,
      requests: #"[{"slot":1,"decode_tok_s":33,"output_tokens":5},{"slot":1,"decode_tok_s":1}]"#,
      history: history)
    XCTAssertFalse(last.running)
    XCTAssertEqual(last.decodeRate, 33)
    XCTAssertEqual(last.outputTokens, 5)
    XCTAssertNil(last.outputLimit)
    XCTAssertEqual(last.peakRate, 20)
    XCTAssertEqual(try reading(idle, history: history).decodeRate, 15)
    XCTAssertNil(try reading(idle).decodeRate)
  }

  func testPrefillProgress() throws {
    let half = try reading(#"{"id":0,"state":"prefill","prompt_tokens":200,"prefill_done":100}"#)
    XCTAssertTrue(half.running)
    XCTAssertTrue(half.reading)
    XCTAssertEqual(half.readProgress, 0.5)
    XCTAssertNil(
      try reading(#"{"id":0,"state":"prefill","prompt_tokens":200,"prefill_done":null}"#)
        .readProgress)
    XCTAssertNil(
      try reading(#"{"id":0,"state":"prefill","prompt_tokens":0,"prefill_done":0}"#).readProgress)
  }

  func testDraftAcceptanceNeedsMoreThanTwentyOffers() throws {
    let few = try reading(#"{"id":0,"drafts_offered":20,"drafts_accepted":10,"draft_len":4}"#)
    XCTAssertNil(few.acceptance)
    XCTAssertNil(few.tokensPerStep)
    XCTAssertEqual(few.draftsRejected, 10)
    let enough = try reading(
      #"{"id":0,"drafts_offered":40,"drafts_accepted":10,"draft_len":4,"accept_pos":[0.5,null]}"#)
    XCTAssertEqual(enough.acceptance, 0.25)
    XCTAssertEqual(enough.tokensPerStep, 2)
    XCTAssertEqual(enough.positionAcceptance, [0.5, nil])
  }
}
