import Foundation

struct SlotReading {
  struct ExpertHits {
    let vram: Double
    let peer, ram, lookupRate, peerRate, ramRate: Double?
  }

  let id: Int?
  let running, reading: Bool
  let api, path: String
  let promptTokens, reusedTokens, outputTokens, outputLimit: Int?
  let contextUsed, contextSize: Int
  let readProgress, decodeRate: Double?
  let firstTokenSeconds, promptSeconds, durationSeconds: Double?
  let started: Double?
  let series, windowSeries: [Double]
  let draftsOffered, draftsAccepted: Int?
  let draftWindow: Double?
  let positionAcceptance: [Double?]
  let hits: ExpertHits?

  init(_ slot: JSON, requests: [JSON], history: [JSON]) {
    let id = slot["id"].integer
    self.id = id
    let state = slot["state"].text
    running =
      slot["is_processing"].number == 1 || ["prefill", "decoding", "generating"].contains(state)
    reading = state == "prefill"

    // A request that never got a slot reports null, which must not match slot 0.
    let last = id.flatMap { id in requests.first { $0["slot"].integer == id } }
    let current = running ? slot : last ?? JSON()
    series = id.flatMap { history.indices.contains($0) ? history[$0].series : nil } ?? []
    windowSeries = slot["accept_hist"].series

    api = current["api"].text
    path = current["path"].text
    promptTokens = current["prompt_tokens"].integer
    reusedTokens = current["reused"].integer
    outputTokens = current[running ? "generated" : "output_tokens"].integer
    outputLimit = running ? slot["max_tokens"].integer.flatMap { $0 > 0 ? $0 : nil } : nil
    contextUsed = slot["ctx_used"].integer ?? 0
    contextSize = slot["n_ctx"].integer ?? 0

    if let prompt = promptTokens, prompt > 0, let done = slot["prefill_done"].number {
      readProgress = min(1, done / Double(prompt))
    } else {
      readProgress = nil
    }
    decodeRate =
      running
      ? slot["tok_s"].number : current["decode_tok_s"].number ?? Self.average(of: series)
    firstTokenSeconds = current["ttft_s"].number
    promptSeconds = current["prompt_ms"].number.map { $0 / 1000 }
    durationSeconds = current["duration_s"].number
    started = running ? slot["started"].number : nil

    draftsOffered = slot["drafts_offered"].integer ?? current["drafts_offered"].integer
    draftsAccepted = slot["drafts_accepted"].integer ?? current["drafts_accepted"].integer
    draftWindow = slot["draft_len"].number ?? current["draft_len"].number
    positionAcceptance = slot["accept_pos"].list.map(\.number)

    let hit = slot["hit"]
    hits = hit["vram"].number.map {
      ExpertHits(
        vram: $0, peer: hit["peer"].number, ram: hit["cpu"].number,
        lookupRate: hit["lookups_s"].number, peerRate: hit["peer_s"].number,
        ramRate: hit["ram_s"].number)
    }
  }

  var cachedTokens: Int? { reusedTokens.map { min(promptTokens ?? 0, max(0, $0)) } }
  var readTokens: Int? { cachedTokens.map { (promptTokens ?? 0) - $0 } }
  var cacheHit: Double? {
    guard let prompt = promptTokens, prompt > 0, let cached = cachedTokens else { return nil }
    return Double(cached) / Double(prompt)
  }
  var contextFraction: Double? {
    contextSize > 0 ? Double(contextUsed) / Double(contextSize) : nil
  }
  var averageRate: Double? { Self.average(of: series) }
  var peakRate: Double? { series.max().flatMap { $0 > 0 ? $0 : nil } }
  var draftsRejected: Int? { draftsOffered.flatMap { n in draftsAccepted.map { n - $0 } } }
  var acceptance: Double? {
    guard let offered = draftsOffered, offered > 20, let accepted = draftsAccepted else {
      return nil
    }
    return Double(accepted) / Double(offered)
  }
  var tokensPerStep: Double? { draftWindow.flatMap { w in acceptance.map { 1 + w * $0 } } }

  func elapsed(at now: Date) -> Double? {
    started.map { max(0, now.timeIntervalSince1970 - $0) }
  }

  private static func average(of series: [Double]) -> Double? {
    let busy = series.filter { $0 > 0 }
    return busy.isEmpty ? nil : busy.reduce(0, +) / Double(busy.count)
  }
}
