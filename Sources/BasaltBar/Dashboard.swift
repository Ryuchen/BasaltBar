import Charts
import SwiftUI
import UniformTypeIdentifiers

func rate(_ value: Double?) -> String { value.map { String(format: "%.1f", $0) } ?? "–" }

struct Root: View {
  @Environment(\.colorScheme) var systemScheme
  private let prefs = Preferences.shared
  @ObservedObject var console: Console
  var body: some View {
    let scale = min(1, max(0.5, ((NSScreen.main?.visibleFrame.height ?? 700) - 22) / 662))
    Group {
      if let api = console.api {
        Dashboard(c: console, api: api).id(ObjectIdentifier(api))
      }
    }.frame(width: 464, height: 662).background(PanelBackground()).font(.mi(12, .medium)).tint(
      prefs.tint
    )
    .environment(\.locale, Locale(identifier: prefs.english ? "en" : "zh-Hans"))
    .environment(
      \.colorScheme,
      prefs.appearance == "system" ? systemScheme : prefs.appearance == "dark" ? .dark : .light
    )
    .scaleEffect(scale).frame(width: 464 * scale, height: 662 * scale)
  }
}

struct Dashboard: View {
  @ObservedObject var c: Console
  let api: API
  @State private var error = ""
  @StateObject private var modelAction = Submission()
  @StateObject private var billing = Submission()
  @State private var settings = false
  @State private var pricing = false
  @State private var slotIndex = 0
  @State private var details = false
  @State private var enlarged = false
  @State private var dismissedLogin = false
  var login: Bool { settings || (c.state.requiresKey && !dismissedLogin) }
  var data: JSON { c.snapshot }
  var body: some View {
    VStack(spacing: 11) {
      HStack(spacing: 10) {
        Brand()
        Text(login ? tr("设置", "Settings") : "Basalt").font(.mi(19, .bold))
        Spacer()
        if !login, let model = c.sample?.model.nonempty {
          Text(model).font(.mi(12, .medium)).foregroundStyle(.secondary)
            .lineLimit(1).truncationMode(.middle).help(model)
        }
        if login {
          Button {
            closeLogin()
          } label: {
            Image(systemName: "xmark").frame(width: 32, height: 32)
          }
          .buttonStyle(.plain).glassControls().help(tr("返回", "Back"))
        } else {
          HStack(spacing: 0) {
            Button {
              export()
            } label: {
              Image(systemName: "square.and.arrow.up").frame(width: 33, height: 33).contentShape(
                Circle())
            }
            .help(tr("导出本次最佳速度", "Export peak speeds")).disabled(c.sample == nil)
            Button {
              c.connect()
            } label: {
              Image(systemName: "arrow.clockwise").frame(width: 33, height: 33).contentShape(
                Circle())
            }.help(tr("重新连接", "Reconnect"))
            Button {
              settings.toggle()
              pricing = false
            } label: {
              Image(systemName: "gearshape").frame(width: 33, height: 33).contentShape(Circle())
            }.help(tr("连接与模型设置", "Settings"))
            Button {
              NSApp.terminate(nil)
            } label: {
              Image(systemName: "power").frame(width: 33, height: 33).contentShape(Circle())
            }.help(tr("退出 Basalt", "Quit BasaltBar"))
          }.buttonStyle(.plain).padding(2).glassControls()
        }
      }
      if !c.keychainNotice.isEmpty {
        Button(c.keychainNotice + " ×") { c.keychainNotice = "" }
          .font(.mi(11)).lineLimit(1).help(c.keychainNotice).foregroundStyle(ember)
      }
      if !error.isEmpty {
        Button(error + " ×") { error = "" }.lineLimit(1).help(error).foregroundStyle(ember)
      }
      Group {
        if login {
          Connection(c: c, busy: modelAction.running, control: control) { closeLogin() }
        } else if pricing {
          Pricing(
            totals: data["totals"], busy: billing.running,
            save: { prices in submitBilling { try await api.updatePricing(prices) } },
            reset: { submitBilling { try await api.resetTotals() } },
            dismiss: { pricing = false }
          ).card()
        } else if c.sample == nil {
          VStack(spacing: 18) {
            Image(systemName: "network").font(.system(size: 36, weight: .light)).foregroundStyle(
              glacier.gradient
            )
            .frame(width: 78, height: 78).background(.thinMaterial, in: Circle())
            VStack(spacing: 6) {
              Text(c.state.title).font(.mi(20, .bold))
              if let detail = c.state.detail {
                Text(detail).lineLimit(4).multilineTextAlignment(.center).textSelection(.enabled)
                  .help(detail)
              }
              Text(c.endpoint).foregroundStyle(.secondary).textSelection(.enabled)
            }
            Button(tr("配置服务器", "Configure server")) { settings = true }.buttonStyle(
              .borderedProminent
            ).controlSize(.large)
          }.padding(32).card()
        } else {
          dashboard
        }
      }.frame(maxWidth: .infinity, maxHeight: .infinity)
      HStack {
        Circle().fill(c.sample == nil ? ember : jade).frame(width: 7).shadow(
          color: jade.opacity(0.4), radius: 3)
        Text(c.state.title)
        Text(c.endpoint).lineLimit(1).truncationMode(.middle).foregroundStyle(.secondary).help(
          c.endpoint)
        Spacer()
        if let s = c.sample, !login {
          Button("\(s.requests) \(tr("次请求", "requests")) · \(s.written) tokens") {
            pricing.toggle()
            settings = false
          }
          .buttonStyle(.plain).fixedSize()
        }
      }.font(.mi(11).monospacedDigit()).padding(.horizontal, 5)
    }.padding(14)
  }
  func closeLogin() {
    dismissedLogin = true
    settings = false
  }
  @MainActor func export() {
    let card = VStack(alignment: .leading, spacing: 22) {
      Label("Basalt", systemImage: "hexagon.fill").font(.mi(30, .bold)).foregroundStyle(ember)
      Text(c.sample?.model ?? "").font(.mi(18, .semibold))
      ForEach(["decode", "prefill"], id: \.self) { field in
        HStack {
          Text(field == "decode" ? tr("最佳解码", "Peak decode") : tr("最佳预填充", "Peak prefill"))
          Spacer()
          Text(rate(data["best"][field]["tok_s"].number) + " tok/s").monospacedDigit()
        }.font(.mi(22, .medium))
      }
    }.padding(42).frame(width: 580).background(basalt).foregroundStyle(.white)
    let renderer = ImageRenderer(content: card)
    renderer.scale = 2
    guard let image = renderer.cgImage else { return }
    let panel = NSSavePanel()
    panel.nameFieldStringValue = "Basalt.png"
    panel.allowedContentTypes = [.png]
    if panel.runModal() == .OK, let url = panel.url {
      do {
        try NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])?.write(
          to: url)
      } catch { self.error = error.localizedDescription }
    }
  }
  func control(_ action: ModelAction) {
    error = ""
    modelAction.run {
      switch action {
      case .load(let id): try await api.loadModel(id)
      case .unload(let id): try await api.unloadModel(id)
      }
    } failed: {
      error = $0
    }
  }
  func submitBilling(_ work: @escaping @MainActor () async throws -> Void) {
    error = ""
    billing.run {
      try await work()
      pricing = false
    } failed: {
      error = $0
    }
  }
  var dashboard: some View {
    VStack(spacing: 10) {
      HStack(spacing: 10) {
        Speed(
          title: "Prefill", symbol: "arrow.down.doc.fill", tint: glacier, number: c.sample?.prefill,
          values: data["history"]["prefill_tok_s_mean"].series, live: c.sample?.state == .reading)
        Speed(
          title: "Decode", symbol: "waveform", tint: jade, number: c.sample?.speed,
          values: c.history, live: c.sample?.state == .generating)
      }.frame(height: details ? 89 : 118)
      if !details {
        ExpertField(map: data["experts_map"], enlarged: $enlarged).card()
        if !enlarged { Hardware(data: data).card() }
      }
      if !enlarged { slots.card() }
    }.frame(maxHeight: .infinity, alignment: .top).onChange(of: data["slots"].list.count) { _, _ in
      slotIndex = 0
      details = false
    }
  }
  var slots: some View {
    let all = data["slots"].list
    return VStack(alignment: .leading, spacing: 9) {
      HStack {
        Image(systemName: "square.stack.3d.up").frame(width: 16).foregroundStyle(.secondary)
        Text(tr("运行槽位", "Slots") + "  \(c.sample?.active ?? 0) / \(c.sample?.total ?? 0)").font(
          .mi(13, .semibold))
        Spacer()
        Text(tr("排队", "Queue") + "  \(c.sample?.queued ?? 0)")
        Spacer()
        Text(tr("输入  ", "Input  ") + "\(data["totals"]["prompt"].int)").lineLimit(1)
          .minimumScaleFactor(0.75)
        StepControl(count: all.count, index: $slotIndex, label: tr("槽位", "Slot"))
      }
      if all.indices.contains(slotIndex) {
        SlotRow(
          slot: SlotReading(
            all[slotIndex], requests: data["requests"].list,
            history: data["history"]["slot_tok_s"].list),
          expanded: $details)
      }
    }.font(.mi(12, .medium).monospacedDigit())
  }
}

extension String { var nonempty: String? { isEmpty ? nil : self } }
extension JSON {
  var name: String { self["id"].text }
}

struct Speed: View {
  let title: String
  let symbol: String
  let tint: Color
  let number: Double?
  let values: [Double]
  let live: Bool
  @Environment(\.accessibilityReduceMotion) var reduce
  var body: some View {
    VStack(alignment: .leading, spacing: 4) {
      HStack(spacing: 6) {
        Image(systemName: symbol).frame(width: 16).foregroundStyle(tint)
        Text(title).font(.mi(13, .semibold))
        Spacer()
        if live { Circle().fill(tint).frame(width: 6, height: 6).shadow(color: tint, radius: 3) }
        Text(live ? tr("实时", "Live") : number == nil ? tr("等待", "Waiting") : tr("上次", "Last")).font(
          .mi(11)
        ).foregroundStyle(.secondary)
      }
      HStack(alignment: .lastTextBaseline, spacing: 5) {
        Text(rate(number)).font(.mi(30, .semibold))
          .monospacedDigit()
          .lineLimit(1).minimumScaleFactor(0.6).contentTransition(.numericText())
          .animation(reduce ? nil : .smooth(duration: 0.28), value: number)
        Text("tok/s").foregroundStyle(.secondary).font(.mi(11))
      }
      Chart(Array(values.enumerated()), id: \.offset) { i, v in
        AreaMark(x: .value(tr("采样", "Sample"), i), y: .value(title, v))
          .interpolationMethod(.monotone).foregroundStyle(
            LinearGradient(
              colors: [tint.opacity(0.44), tint.opacity(0.01)], startPoint: .top, endPoint: .bottom)
          )
        LineMark(x: .value(tr("采样", "Sample"), i), y: .value(title, v)).interpolationMethod(
          .monotone
        )
        .foregroundStyle(tint).lineStyle(StrokeStyle(lineWidth: 1.7, lineCap: .round))
        if i == values.count - 1 && live {
          PointMark(x: .value(tr("采样", "Sample"), i), y: .value(title, v)).foregroundStyle(tint)
            .symbolSize(20)
        }
      }.chartXAxis(.hidden).chartYAxis(.hidden).chartYScale(
        domain: 0...max(1, (values.max() ?? 0) * 1.12)
      )
      .animation(reduce ? nil : .easeInOut(duration: 0.32), value: values)
    }.card()
  }
}

struct Hardware: View {
  @State private var gpuIndex = 0
  let data: JSON
  var body: some View {
    let cpu = HostCPU(data)
    let hw = data["hardware"]
    let spec = data["hardware_static"]
    let gpus = hw["gpus"].list
    VStack(alignment: .leading, spacing: 7) {
      HStack {
        Image(systemName: "cpu").frame(width: 16).foregroundStyle(glacier)
        Text(cpu.model).font(.mi(13, .semibold)).lineLimit(1).minimumScaleFactor(0.85)
          .truncationMode(.middle).help(cpu.detail)
        Spacer(minLength: 4)
        Text(tr("负载  ", "Load  ") + "\(cpu.load)").fixedSize().help(
          tr("服务器整体 CPU 使用率", "Overall server CPU utilization"))
      }
      memory("RAM", hw["ram_used"], hw["ram_total"])
      if !gpus.isEmpty {
        let i = min(gpuIndex, gpus.count - 1)
        let g = gpus[i]
        let index = g["index"].number.map { Int($0) } ?? i
        let name =
          g["name"].text.nonempty ?? spec["gpus"].list.first { $0["index"].int == index }?["name"]
          .text ?? ""
        let shortName = name.replacingOccurrences(
          of: #"^NVIDIA\s+(GeForce\s+)?"#, with: "", options: .regularExpression)
        Divider()
        HStack {
          Image(systemName: "square.3.layers.3d").frame(width: 16).foregroundStyle(jade)
          Text("GPU \(index)   " + (gpus.count > 1 ? shortName : name)).font(.mi(13, .semibold))
            .lineLimit(1).help(name)
          StepControl(count: gpus.count, index: $gpuIndex, label: "GPU")
          Spacer(minLength: 0)
          Text(
            "\(rate(g["util"].number))%   \(rate(g["power"].number)) W   \(rate(g["temp"].number)) °C"
          ).fixedSize()
        }
        memory(tr("显存", "VRAM"), g["mem_used"], g["mem_total"])
      }
    }.font(.mi(12, .medium).monospacedDigit())
  }
  func memory(_ title: String, _ used: JSON, _ total: JSON) -> some View {
    let reading = MemoryReading(used, total)
    return HStack {
      Text(title).foregroundStyle(.secondary).frame(width: 32, alignment: .leading)
      if let fraction = reading.fraction {
        Usage(fraction: fraction, tint: title == "RAM" ? glacier : jade)
      } else {
        Spacer(minLength: 0)
      }
      Text(reading.label).fixedSize()
    }.help(reading.detail)
  }
}
