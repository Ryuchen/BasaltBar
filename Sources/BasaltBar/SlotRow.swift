import Charts
import SwiftUI

struct SlotRow: View {
  let slot: JSON
  let last: JSON?
  let series: [Double]
  @Binding var expanded: Bool
  @Environment(\.accessibilityReduceMotion) var reduce

  private var running: Bool {
    slot["is_processing"].int == 1
      || ["prefill", "decoding", "generating"].contains(slot["state"].text)
  }
  private var reading: Bool { slot["state"].text == "prefill" }
  private var current: JSON { running ? slot : last ?? JSON() }
  private var prompt: Int { current["prompt_tokens"].int }
  private var cached: Int { min(prompt, max(0, current["reused"].int)) }
  private var output: JSON { current[running ? "generated" : "output_tokens"] }
  private var offered: Double? { slot["drafts_offered"].number ?? current["drafts_offered"].number }
  private var accepted: Double? {
    slot["drafts_accepted"].number ?? current["drafts_accepted"].number
  }
  private var window: Double? { slot["draft_len"].number ?? current["draft_len"].number }
  private var acceptance: Double? {
    guard let offered, offered > 20, let accepted else { return nil }
    return accepted / offered
  }
  private var average: Double? {
    let busy = series.filter { $0 > 0 }
    return busy.isEmpty ? nil : busy.reduce(0, +) / Double(busy.count)
  }
  private var speed: String {
    if reading {
      guard prompt > 0, let done = slot["prefill_done"].number else { return tr("预填充", "Prefill") }
      return tr("预填充 ", "Prefill ") + percent(min(1, done / Double(prompt)))
    }
    let value = running ? slot["tok_s"].number : current["decode_tok_s"].number ?? average
    return (running ? tr("解码 ", "Decode ") : value == nil ? tr("空闲", "Idle") : tr("上次 ", "Last "))
      + (value == nil ? "" : rate(value) + " tok/s")
  }
  private func percent(_ value: Double?) -> String {
    value.map { String(format: "%.0f%%", $0 * 100) } ?? "–"
  }
  private func seconds(_ value: Double?) -> String {
    value.map { String(format: "%.2f s", $0) } ?? "–"
  }
  private func count(_ value: Double?) -> String {
    value.flatMap { Int(exactly: $0)?.formatted() } ?? "–"
  }
  private var hitRate: String {
    guard prompt > 0, current["reused"].number != nil else { return "–" }
    return percent(Double(cached) / Double(prompt))
  }
  private var outputText: String {
    let limit = slot["max_tokens"].int
    return count(output.number) + (running && limit > 0 ? "/" + limit.formatted() : "")
  }

  var body: some View {
    VStack(spacing: 8) {
      Button {
        withAnimation(reduce ? nil : .smooth(duration: 0.26)) { expanded.toggle() }
      } label: {
        VStack(spacing: 8) {
          HStack(spacing: 8) {
            Text(expanded ? tr("返回  #", "Back  #") + "\(slot.index)" : "#\(slot.index)")
              .foregroundStyle(ember).bold()
            Text(speed).fixedSize()
            Usage(
              fraction: Double(slot["ctx_used"].int) / Double(max(1, slot["n_ctx"].int)),
              tint: .indigo)
            Text("\(slot["ctx_used"].int) / \(slot["n_ctx"].int)").fixedSize()
            Image(systemName: "chevron.right").font(.caption.bold()).rotationEffect(
              .degrees(expanded ? 180 : 0))
          }
          HStack(spacing: 8) {
            metric(tr("输出", "Output"), outputText)
            metric(tr("首字延迟", "TTFT"), seconds(current["ttft_s"].number))
            metric(tr("缓存命中", "Cache hit"), hitRate)
            metric(tr("草稿接受", "Draft hit"), percent(acceptance))
          }
        }.contentShape(Rectangle())
      }.buttonStyle(.plain).help(
        expanded ? tr("收起槽位统计", "Collapse slot") : tr("展开槽位统计", "Expand slot"))
      if expanded {
        details.transition(.opacity)
      }
    }.monospacedDigit()
  }

  private func metric(_ name: String, _ value: String) -> some View {
    VStack(alignment: .leading, spacing: 2) {
      Text(name).font(.mi(11)).foregroundStyle(.secondary).lineLimit(1)
      Text(value).font(.mi(12, .medium)).lineLimit(1).minimumScaleFactor(0.85).frame(
        height: 17, alignment: .leading)
    }.frame(maxWidth: .infinity, alignment: .leading)
  }

  private var details: some View {
    VStack(alignment: .leading, spacing: 6) {
      Divider()
      HStack {
        Text(running ? tr("当前请求", "Current request") : tr("上次请求", "Last request")).bold()
        Text(current["api"].text).foregroundStyle(.secondary).lineLimit(1)
        Spacer()
        Text(current["path"].text).lineLimit(1).truncationMode(.middle)
      }
      HStack {
        metric(tr("输入", "Input"), count(current["prompt_tokens"].number))
        metric(tr("前缀复用", "Reused"), count(current["reused"].number))
        metric(
          tr("实际读取", "Read"), current["reused"].number == nil ? "–" : (prompt - cached).formatted())
        metric(tr("读取耗时", "Read time"), seconds(current["prompt_ms"].number.map { $0 / 1000 }))
      }
      HStack {
        metric(
          tr("上下文", "Context"),
          slot["n_ctx"].int > 0
            ? percent(Double(slot["ctx_used"].int) / Double(slot["n_ctx"].int)) : "–")
        metric(
          running ? tr("已用时", "Elapsed") : tr("总耗时", "Duration"),
          seconds(
            running
              ? slot["started"].number.map { max(0, Date().timeIntervalSince1970 - $0) }
              : current["duration_s"].number))
        metric(tr("平均 tok/s", "Avg tok/s"), rate(average))
        metric(tr("峰值 tok/s", "Peak tok/s"), rate(series.max().flatMap { $0 > 0 ? $0 : nil }))
      }
      if !series.isEmpty {
        let ticks = slot["accept_hist"].series
        let scale = (series.max() ?? 1) / max(1, ticks.max() ?? 1)
        Chart(Array(series.enumerated()), id: \.offset) { i, v in
          if ticks.indices.contains(i), ticks[i] > 0 {
            BarMark(
              x: .value(tr("采样", "Sample"), i),
              y: .value(tr("窗口长度（相对）", "Relative window"), ticks[i] * scale)
            ).foregroundStyle(
              .indigo.opacity(0.22))
          }
          LineMark(x: .value(tr("采样", "Sample"), i), y: .value(tr("解码", "Decode"), v))
            .foregroundStyle(jade)
        }.chartXAxis(.hidden).chartYAxis(.hidden).frame(height: 30)
          .help(tr("解码速度曲线，背景柱为相对窗口长度", "Decode rate and relative window size"))
      }
      if offered != nil || window != nil { drafts }
      let hit = slot["hit"]
      if hit["vram"].number != nil {
        Divider()
        Text(tr("专家访问", "Expert hits")).bold()
        HStack {
          metric(tr("显存", "VRAM"), percent(hit["vram"].number))
          metric(tr("其他 GPU", "Peer"), percent(hit["peer"].number))
          metric(tr("内存", "RAM"), percent(hit["cpu"].number))
        }
        HStack {
          metric(tr("总访问 /s", "Hits/s"), rate(hit["lookups_s"].number))
          metric(tr("跨卡 /s", "Peer/s"), rate(hit["peer_s"].number))
          metric(tr("内存 /s", "RAM/s"), rate(hit["ram_s"].number))
        }
      }
    }
  }

  private var drafts: some View {
    VStack(alignment: .leading, spacing: 6) {
      Divider()
      Text(tr("推测解码", "Speculative decoding")).bold()
      HStack {
        metric(tr("接受 / 提议", "Taken / sent"), count(accepted) + " / " + count(offered))
        metric(tr("拒绝", "Rejected"), count(offered.flatMap { n in accepted.map { n - $0 } }))
        metric(tr("平均窗口", "Avg window"), rate(window))
        metric(
          tr("每步 tokens", "Tokens/step"),
          rate(window.flatMap { w in acceptance.map { 1 + w * $0 } }))
      }
      let positions = slot["accept_pos"].list
      if !positions.isEmpty {
        HStack {
          ForEach(Array(positions.enumerated()), id: \.offset) { i, position in
            Usage(fraction: position.number ?? 0, tint: .indigo).help(
              tr("位置 ", "Position ") + "\(i+1) · \(tr("接受率", "acceptance")) "
                + percent(position.number))
          }
        }
      }
    }
  }
}
