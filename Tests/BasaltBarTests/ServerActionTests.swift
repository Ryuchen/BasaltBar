import XCTest

@testable import BasaltBar

#if canImport(FoundationNetworking)
  import FoundationNetworking
#endif

private actor Server {
  let status: Int
  let reply: String
  private(set) var requests: [URLRequest] = []

  init(status: Int = 200, reply: String = "{}") {
    self.status = status
    self.reply = reply
  }

  func answer(_ request: URLRequest) throws -> (Data, URLResponse) {
    requests.append(request)
    let response = HTTPURLResponse(
      url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!
    return (Data(reply.utf8), response)
  }
}

final class ServerActionTests: XCTestCase {
  private func api(_ server: Server) throws -> API {
    API(try XCTUnwrap(URL(string: "http://example.test/base/")), "secret") {
      try await server.answer($0)
    }
  }

  private func body(_ request: URLRequest) throws -> NSDictionary {
    try XCTUnwrap(
      JSONSerialization.jsonObject(with: XCTUnwrap(request.httpBody)) as? NSDictionary)
  }

  func testModelActionsOutlastTheDefaultTimeout() async throws {
    let server = Server()
    try await api(server).loadModel("a")
    try await api(server).unloadModel("b")
    let requests = await server.requests
    XCTAssertEqual(
      requests.map { $0.url?.absoluteString },
      ["http://example.test/base/v1/load", "http://example.test/base/v1/unload"])
    XCTAssertEqual(try requests.map(body), [["model": "a"], ["model": "b"]])
    for request in requests {
      XCTAssertEqual(request.httpMethod, "POST")
      XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer secret")
      XCTAssertGreaterThanOrEqual(request.timeoutInterval, 600)
    }
  }

  func testBillingRequests() async throws {
    let server = Server()
    try await api(server).updatePricing([
      "cost_input_per_million": 2, "cost_output_per_million": nil,
    ])
    try await api(server).resetTotals()
    let requests = await server.requests
    XCTAssertEqual(requests.map { $0.url?.path }, ["/base/api/pricing", "/base/api/totals-reset"])
    XCTAssertEqual(
      try requests.map(body),
      [["cost_input_per_million": 2, "cost_output_per_million": NSNull()], [:]])
    XCTAssertEqual(requests.map(\.timeoutInterval), [30, 30])
  }

  func testRefusalKeepsTheServerReason() async throws {
    let busy = Server(
      status: 409, reply: #"{"error":{"type":"model_busy","message":"a request is running"}}"#)
    do {
      try await api(busy).loadModel("a")
      XCTFail("Expected a refusal")
    } catch {
      XCTAssertEqual((error as? Failure)?.code, 409)
      XCTAssertEqual(error.localizedDescription, "a request is running")
    }
    do {
      try await api(Server(status: 502, reply: "<html>")).resetTotals()
      XCTFail("Expected a refusal")
    } catch {
      XCTAssertEqual(error.localizedDescription, "HTTP 502")
    }
  }

  @MainActor func testSubmissionRunsOneAtATime() async {
    let submission = Submission()
    let (gate, open) = AsyncStream<Void>.makeStream()
    var runs = 0
    var errors: [String] = []
    let first = submission.run {
      runs += 1
      for await _ in gate {}
      throw ServerError(message: "refused")
    } failed: {
      errors.append($0)
    }
    XCTAssertTrue(submission.running)
    XCTAssertNil(submission.run({ runs += 1 }, failed: { errors.append($0) }))
    open.finish()
    await first?.value
    XCTAssertFalse(submission.running)
    XCTAssertEqual(errors, ["refused"])
    await submission.run({ runs += 1 }, failed: { errors.append($0) })?.value
    XCTAssertEqual(runs, 2)
    XCTAssertEqual(errors, ["refused"])
  }

  func testOnlyEditedPricesAreSent() {
    let keys = PriceForm.keys
    var form = PriceForm(JSON([keys[0]: 3.0, keys[1]: 0.0, keys[2]: 3.0, keys[3]: 0.5]))
    XCTAssertEqual(form.values, [3, 0, 3, 0.5])
    XCTAssertTrue(form.changes.isEmpty)
    form.values[0] = 4
    form.values[3] = nil
    XCTAssertEqual(form.changes, [keys[0]: 4, keys[3]: nil])
    XCTAssertTrue(form.valid)
    form.values[1] = -1
    XCTAssertFalse(form.valid)
    XCTAssertEqual(PriceForm().values, [nil, nil, nil, nil])
  }
}
