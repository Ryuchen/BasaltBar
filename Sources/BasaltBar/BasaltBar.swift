import SwiftUI

struct Sample {
  let model, state: String
  let speed, prefill: Double?
  let active, total, queued, requests, written: Int
  var label: String {
    [
      "idle": "空闲", "reading": "预填充", "generating": "生成中", "loading": "加载中",
      "offline": "离线", "locked": "需要密钥", "connecting": "连接中",
    ][state] ?? state
  }
  var prefillText: String { prefill.map { String(format: "%.0f", $0) } ?? "–" }
  var barText: String { "Prefill \(prefillText) · Decode \(rate(speed)) tok/s" }
}

struct BarMeter {
  let sample: Sample?
  let status: String

  var image: NSImage {
    let font =
      NSFont(name: "MiSans-Medium", size: 12)
      ?? NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium)
    let style: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: NSColor.black]
    func line(_ value: String) -> CTLine {
      CTLineCreateWithAttributedString(NSAttributedString(string: value, attributes: style))
    }
    func width(_ value: String) -> CGFloat {
      ceil(CTLineGetTypographicBounds(line(value), nil, nil, nil))
    }
    var runs: [(CTLine, CGFloat)] = []
    var edge: CGFloat = 0
    func append(_ value: String, minimum: CGFloat = 0, gap: CGFloat = 0) {
      let text = line(value)
      let length = CTLineGetTypographicBounds(text, nil, nil, nil)
      edge += gap + max(minimum, ceil(length))
      runs.append((text, edge - length))
    }
    if let sample {
      append("Prefill")
      append(sample.prefillText, minimum: width("8888"), gap: 4)
      append("·", gap: 6)
      append("Decode", gap: 6)
      append(rate(sample.speed), minimum: width("888.8"), gap: 4)
      append("tok/s", gap: 4)
    } else {
      append("Basalt " + status)
    }
    let size = NSSize(width: edge + 20, height: 18)
    let baseline = (size.height - font.capHeight) / 2
    let content = runs
    let textWidth = edge
    let result = NSImage(size: size, flipped: false) { rect in
      guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
      ctx.saveGState()
      defer { ctx.restoreGState() }
      let y = ctx.convertToUserSpace(
        CGPoint(x: 0, y: ctx.convertToDeviceSpace(CGPoint(x: 0, y: baseline)).y.rounded())
      ).y
      let center = CGPoint(x: 7, y: y + font.capHeight / 2)
      ctx.setFillColor(NSColor.black.cgColor)
      for i in 0..<6 {
        let angle = Double(i) * Double.pi / 3 + Double.pi / 6
        let p = CGPoint(x: center.x + 6.6 * cos(angle), y: center.y + 6.6 * sin(angle))
        if i == 0 { ctx.move(to: p) } else { ctx.addLine(to: p) }
      }
      ctx.closePath()
      ctx.fillPath()
      ctx.textMatrix = .identity
      for (text, x) in content {
        ctx.textPosition = CGPoint(x: rect.maxX - textWidth + x, y: y)
        CTLineDraw(text, ctx)
      }
      return true
    }
    result.isTemplate = true
    return result
  }
}

@main struct BasaltBar: App {
  @StateObject private var console = Console()
  var body: some Scene {
    MenuBarExtra {
      Root(console: console)
    } label: {
      Image(
        nsImage: BarMeter(sample: console.sample, status: localizedStatus(console.status)).image
      )
      .accessibilityLabel(console.sample?.barText ?? "Basalt " + localizedStatus(console.status))
    }.menuBarExtraStyle(.window)
  }
}
