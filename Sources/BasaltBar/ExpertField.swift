import SwiftUI

struct ExpertGrid {
  let count: Int
  let columns: Int
  let pitch: CGSize

  init(count: Int, size: CGSize) {
    self.count = count
    let aspect = max(1, size.width) / max(1, size.height)
    let ideal = max(1, Int(sqrt(Double(count) / aspect).rounded()))
    let rows =
      count == 576
      ? (aspect > 3 ? 12 : 16)
      : ([ideal, ideal + 1, max(1, ideal - 1)].first { count % $0 == 0 } ?? ideal)
    columns = max(1, (count + rows - 1) / rows)
    pitch = CGSize(width: size.width / Double(columns), height: size.height / Double(rows))
  }

  func center(_ index: Int) -> CGPoint {
    CGPoint(
      x: (Double(index % columns) + 0.5) * pitch.width,
      y: (Double(index / columns) + 0.5) * pitch.height)
  }

  func index(_ point: CGPoint) -> Int? {
    guard pitch.width > 0, pitch.height > 0, point.x >= 0, point.y >= 0 else { return nil }
    let col = Int(point.x / pitch.width)
    let row = Int(point.y / pitch.height)
    let id = row * columns + col
    return col < columns && id < count ? id : nil
  }

  // Match expert_map_begin for both layer-major pairs and dense weight bytes.
  static func span(_ index: Int, total: Int, count: Int) -> Range<Int> {
    func start(_ n: Int) -> Int { (total / count) * n + (total % count) * n / count }
    return start(index)..<start(index + 1)
  }
}

private struct Cell {
  let tier: Int
  let rate: Double?
}

struct ExpertField: View {
  private let cells: [Cell]
  private let weights: Bool
  private let total: Int
  private let peak: Double
  private let active: Int
  private let sum: Double
  private let counts: [Int]
  private let names = ["显存", "其他 GPU", "内存", "SSD"]
  @Binding var enlarged: Bool
  @Environment(\.colorScheme) private var scheme
  @Environment(\.accessibilityReduceMotion) private var reduce
  @State private var hover: Int?
  @State private var pin: Int?
  @State private var highlight: Int?
  @State private var visible = false

  init(map: JSON, enlarged: Binding<Bool>) {
    _enlarged = enlarged
    let tiers = map["tier"].list
    let routed = map["routed"].list
    weights = map["kind"].text == "weights"
    total = max(0, map["total"].int)
    let entries = tiers.enumerated().map { i, tier in
      Cell(
        tier: tier.int, rate: routed.indices.contains(i) ? routed[i].number : nil)
    }
    cells = entries
    let rates = entries.compactMap(\.rate)
    peak = rates.max() ?? 0
    active = rates.filter { $0 > 0 }.count
    sum = rates.reduce(0, +)
    counts = (0..<4).map { tier in entries.filter { $0.tier == tier }.count }
  }

  private var palette: [Color] {
    scheme == .dark
      ? [
        Color(red: 0.31, green: 0.81, blue: 1), Color(red: 0.69, green: 0.54, blue: 1), jade,
        .orange,
      ]
      : [.blue, .indigo, Color(red: 0, green: 0.6, blue: 0.46), .orange]
  }

  private var selected: Int? {
    guard let i = pin ?? hover, cells.indices.contains(i) else { return nil }
    return i
  }
  private func precise(_ value: Double?) -> String {
    value.map { $0.formatted(.number.precision(.fractionLength(2))) } ?? "–"
  }
  private func label(_ tier: Int) -> String { names.indices.contains(tier) ? names[tier] : "未知" }
  private var totalLabel: String {
    weights ? precise(Double(total) / 1_073_741_824) + " GiB" : total.formatted() + " 个层-专家组合"
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 7) {
      HStack(spacing: 7) {
        Image(systemName: "square.grid.3x3.fill").frame(width: 16).foregroundStyle(.secondary)
        Text(weights ? "权重分布" : "专家分布").font(.mi(13, .semibold))
        if !cells.isEmpty {
          Text(totalLabel).foregroundStyle(.secondary).font(.mi(11))
          Spacer(minLength: 0)
          Text(weights ? "\(cells.count) 组" : "活跃 \(active) / \(cells.count)").monospacedDigit()
          Button {
            withAnimation(reduce ? nil : .smooth(duration: 0.24)) {
              hover = nil
              enlarged.toggle()
            }
          } label: {
            Image(
              systemName: enlarged
                ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right"
            )
            .frame(width: 24, height: 22).background(.primary.opacity(0.06), in: Capsule())
          }.buttonStyle(.plain).help(enlarged ? "返回概览" : "放大分布图")
        } else {
          Spacer()
          Text("暂无分布数据").foregroundStyle(.secondary)
        }
      }.lineLimit(1).minimumScaleFactor(0.8)
      if !cells.isEmpty {
        grid
        readout
        legend
        if enlarged {
          Divider()
          Text(
            weights
              ? "每格表示一段连续权重，颜色表示占比最大的存储层。" : "每格按层和专家顺序分组。颜色表示引擎标记的存储层，亮度按本帧访问速率对数映射。点击锁定，再次点击解锁。"
          )
          .font(.mi(11)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
      }
    }.onChange(of: cells.count) { _, _ in
      pin = nil
      hover = nil
    }
    .onChange(of: total) { _, _ in
      pin = nil
      hover = nil
    }
  }

  private var grid: some View {
    GeometryReader { geo in
      let layout = ExpertGrid(count: cells.count, size: geo.size)
      let animate = visible && !reduce && !weights && peak > 0
      let colors = palette
      TimelineView(.animation(minimumInterval: 1.0 / 15, paused: !animate)) { tick in
        Canvas { ctx, _ in
          let time = animate ? tick.date.timeIntervalSinceReferenceDate : 0
          draw(&ctx, layout: layout, colors: colors, time: time)
        }
      }
      .contentShape(Rectangle())
      .onContinuousHover { phase in
        if case .active(let p) = phase { hover = layout.index(p) } else { hover = nil }
      }
      .onTapGesture { point in
        let hit = layout.index(point)
        pin = hit == pin ? nil : hit
      }
    }.frame(height: enlarged ? 243 : 86)
      .onAppear { visible = true }
      .onDisappear {
        visible = false
        hover = nil
        highlight = nil
      }
      .accessibilityLabel("活跃分组 \(active)，共 \(cells.count) 组")
  }

  private var readout: some View {
    HStack(spacing: 6) {
      if let selected {
        let cell = cells[selected]
        let span = ExpertGrid.span(selected, total: total, count: cells.count)
        Image(systemName: pin == nil ? "scope" : "pin.fill").foregroundStyle(.secondary)
        Text("#\(selected+1)").font(.mi(11, .semibold))
        Text(label(cell.tier))
        if weights {
          Text("\(span.count) B")
        } else {
          Text("组合序号 \(span.lowerBound+1)–\(span.upperBound)")
          Spacer(minLength: 0)
          Text(precise(cell.rate) + " 次/s")
          if sum > 0, let value = cell.rate {
            Text(precise(100 * value / sum) + "%").foregroundStyle(.secondary)
          }
        }
      } else if let highlight {
        Text(label(highlight) + " · \(counts[highlight]) 组")
        Spacer()
        Text(precise(100 * Double(counts[highlight]) / Double(cells.count)) + "% 分组占比")
      } else if weights {
        Text("权重切片").foregroundStyle(.secondary)
        Spacer()
        Text("悬停查看分组字节数").foregroundStyle(.secondary)
      } else {
        Text("访问").foregroundStyle(.secondary)
        Text(precise(sum) + " 次/s")
        Spacer()
        Text("最活跃组").foregroundStyle(.secondary)
        Text(precise(peak) + " 次/s")
      }
    }.font(.mi(11, .medium).monospacedDigit()).frame(maxWidth: .infinity, alignment: .leading)
      .lineLimit(1).minimumScaleFactor(0.72)
  }

  private var legend: some View {
    HStack(spacing: 6) {
      ForEach(0..<4) { i in
        HStack(spacing: 4) {
          RoundedRectangle(cornerRadius: 2).fill(palette[i]).frame(width: 8, height: 8)
          Text(names[i]).foregroundStyle(.secondary)
          Text("\(counts[i])").monospacedDigit()
        }.contentShape(Rectangle()).onHover { over in highlight = over ? i : nil }
          .help("按引擎标记的分组数，悬停突出该层")
        if i < 3 { Spacer(minLength: 0) }
      }
    }.font(.mi(11))
  }

  private func draw(_ ctx: inout GraphicsContext, layout: ExpertGrid, colors: [Color], time: Double)
  {
    let width = min(18, layout.pitch.width * 0.82)
    let height = min(18, layout.pitch.height * 0.81)
    let scale = peak > 0 ? log1p(peak) : 1
    let phase = time == 0 ? 1 : 0.72 + 0.28 * sin(time * 4)
    for (i, cell) in cells.enumerated() {
      let center = layout.center(i)
      let box = CGRect(
        x: center.x - width / 2, y: center.y - height / 2, width: width, height: height)
      let path = Path(roundedRect: box, cornerRadius: min(width, height) * 0.28)
      let color = colors.indices.contains(cell.tier) ? colors[cell.tier] : .gray
      let dim = highlight != nil && highlight != cell.tier
      let value = max(0, cell.rate ?? 0)
      let intensity = log1p(value) / scale
      let alpha = weights ? 0.75 : value > 0 ? 0.38 + intensity * 0.62 : 0.22
      ctx.fill(path, with: .color(color.opacity(dim ? 0.05 : alpha)))
      if !dim && !weights && value > 0 {
        let r = min(width, height) * 0.17
        ctx.fill(
          Path(ellipseIn: CGRect(x: center.x - r, y: center.y - r, width: 2 * r, height: 2 * r)),
          with: .color(.white.opacity(phase)))
      }
      if selected == i { ctx.stroke(path, with: .color(.primary), lineWidth: 1.3) }
    }
  }
}
