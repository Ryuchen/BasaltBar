import Charts
import SwiftUI

struct SlotRow: View {
  let slot: SlotReading
  @Binding var expanded: Bool
  @Environment(\.accessibilityReduceMotion) var reduce

  private var label: String { "#" + (slot.id.map(String.init) ?? "–") }
  private var speed: String {
    if slot.reading {
      guard let progress = slot.readProgress else { return tr("预填充", "Prefill") }
      return tr("预填充 ", "Prefill ") + percent(progress)
    }
    let value = slot.decodeRate
    return
      (slot.running
      ? tr("解码 ", "Decode ") : value == nil ? tr("空闲", "Idle") : tr("上次 ", "Last "))
      + (value == nil ? "" : rate(value) + " tok/s")
  }
  private func percent(_ value: Double?) -> String {
    value.map { String(format: "%.0f%%", $0 * 100) } ?? "–"
  }
  private func seconds(_ value: Double?) -> String {
    value.map { String(format: "%.2f s", $0) } ?? "–"
  }
  private func count(_ value: Int?) -> String { value?.formatted() ?? "–" }
  private var outputText: String {
    count(slot.outputTokens) + (slot.outputLimit.map { "/" + $0.formatted() } ?? "")
  }

  var body: some View {
    VStack(spacing: 8) {
      Button {
        withAnimation(reduce ? nil : .smooth(duration: 0.26)) { expanded.toggle() }
      } label: {
        VStack(spacing: 8) {
          HStack(spacing: 8) {
            Text(expanded ? tr("返回  ", "Back  ") + label : label)
              .foregroundStyle(ember).bold()
            Text(speed).fixedSize()
            Usage(fraction: slot.contextFraction ?? 0, tint: .indigo)
            Text("\(slot.contextUsed) / \(slot.contextSize)").fixedSize()
            Image(systemName: "chevron.right").font(.caption.bold()).rotationEffect(
              .degrees(expanded ? 180 : 0))
          }
          HStack(spacing: 8) {
            metric(tr("输出", "Output"), outputText)
            metric(tr("首字延迟", "TTFT"), seconds(slot.firstTokenSeconds))
            metric(tr("缓存命中", "Cache hit"), percent(slot.cacheHit))
            metric(tr("草稿接受", "Draft hit"), percent(slot.acceptance))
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
        Text(slot.running ? tr("当前请求", "Current request") : tr("上次请求", "Last request")).bold()
        Text(slot.api).foregroundStyle(.secondary).lineLimit(1)
        Spacer()
        Text(slot.path).lineLimit(1).truncationMode(.middle)
      }
      HStack {
        metric(tr("输入", "Input"), count(slot.promptTokens))
        metric(tr("前缀复用", "Reused"), count(slot.reusedTokens))
        metric(tr("实际读取", "Read"), count(slot.readTokens))
        metric(tr("读取耗时", "Read time"), seconds(slot.promptSeconds))
      }
      HStack {
        metric(tr("上下文", "Context"), percent(slot.contextFraction))
        metric(
          slot.running ? tr("已用时", "Elapsed") : tr("总耗时", "Duration"),
          seconds(slot.running ? slot.elapsed(at: Date()) : slot.durationSeconds))
        metric(tr("平均 tok/s", "Avg tok/s"), rate(slot.averageRate))
        metric(tr("峰值 tok/s", "Peak tok/s"), rate(slot.peakRate))
      }
      if !slot.series.isEmpty {
        let series = slot.series
        let ticks = slot.windowSeries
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
      if slot.draftsOffered != nil || slot.draftWindow != nil { drafts }
      if let hits = slot.hits {
        Divider()
        Text(tr("专家访问", "Expert hits")).bold()
        HStack {
          metric(tr("显存", "VRAM"), percent(hits.vram))
          metric(tr("其他 GPU", "Peer"), percent(hits.peer))
          metric(tr("内存", "RAM"), percent(hits.ram))
        }
        HStack {
          metric(tr("总访问 /s", "Hits/s"), rate(hits.lookupRate))
          metric(tr("跨卡 /s", "Peer/s"), rate(hits.peerRate))
          metric(tr("内存 /s", "RAM/s"), rate(hits.ramRate))
        }
      }
    }
  }

  private var drafts: some View {
    VStack(alignment: .leading, spacing: 6) {
      Divider()
      Text(tr("推测解码", "Speculative decoding")).bold()
      HStack {
        metric(
          tr("接受 / 提议", "Taken / sent"),
          count(slot.draftsAccepted) + " / " + count(slot.draftsOffered))
        metric(tr("拒绝", "Rejected"), count(slot.draftsRejected))
        metric(tr("平均窗口", "Avg window"), rate(slot.draftWindow))
        metric(tr("每步 tokens", "Tokens/step"), rate(slot.tokensPerStep))
      }
      let positions = slot.positionAcceptance
      if !positions.isEmpty {
        HStack {
          ForEach(Array(positions.enumerated()), id: \.offset) { i, position in
            Usage(fraction: position ?? 0, tint: .indigo).help(
              tr("位置 ", "Position ") + "\(i+1) · \(tr("接受率", "acceptance")) "
                + percent(position))
          }
        }
      }
    }
  }
}
