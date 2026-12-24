import SwiftUI

struct Connection: View {
  @ObservedObject var c: Console
  let control: (String, String) -> Void
  let dismiss: () -> Void
  @State private var address = ""
  @State private var key = ""
  @State private var revealed = false
  @State private var remember = true
  @State private var savedURL: URL?
  @State private var deletion: URL?
  @State private var checking = false
  private var saved: Bool { savedURL != nil && savedURL == url }
  private var placeholder: String {
    saved && remember
      ? tr("已保存，留空沿用或输入新密钥", "Saved · leave blank to reuse") : tr("输入 API 密钥", "Enter API key")
  }
  @FocusState private var focus: Field?
  @Environment(\.colorScheme) var scheme
  private enum Field { case server, secret }
  private var url: URL? { Console.address(address) }
  private var refused: Bool { c.state.requiresKey && c.hasKey && url == Console.address(c.endpoint) }
  private var valid: Bool {
    !checking && url != nil
      && (!c.state.requiresKey || url != Console.address(c.endpoint)
        || !key.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        || (remember && saved && !refused))
  }

  var body: some View {
    VStack(spacing: 10) {
      AppearanceSettings()
      modelSettings
      VStack(alignment: .leading, spacing: 10) {
        field(tr("服务器地址", "Server URL"), symbol: "server.rack", id: .server) {
          TextField("https://basalt.example.com", text: $address)
            .focused($focus, equals: .server).onSubmit { focus = .secret }
            .onChange(of: address) { _, _ in
              key = ""
              revealed = false
            }
          if !address.isEmpty {
            Button {
              address = ""
              focus = .server
            } label: {
              Image(systemName: "xmark.circle.fill")
            }
            .help(tr("清空地址", "Clear URL"))
          }
        }
        field(tr("API 密钥", "API key"), symbol: "lock", id: .secret) {
          Group {
            if revealed {
              TextField(placeholder, text: $key)
            } else {
              SecureField(placeholder, text: $key)
            }
          }.focused($focus, equals: .secret).onSubmit(connect)
          Button {
            revealed.toggle()
            focus = .secret
          } label: {
            Image(systemName: revealed ? "eye.slash" : "eye")
          }.help(revealed ? tr("隐藏密钥", "Hide key") : tr("显示密钥", "Show key"))
        }
        HStack {
          Toggle(tr("存入本机钥匙串", "Save in Keychain"), isOn: $remember).toggleStyle(.switch)
            .controlSize(.small)
          Spacer()
          if saved {
            Button(tr("移除已存密钥", "Remove saved key"), role: .destructive) { deletion = url }
              .buttonStyle(.plain).foregroundStyle(.red)
          }
        }.font(.mi(12, .medium)).padding(.horizontal, 4)
          .confirmationDialog(
            tr("从本机钥匙串移除此服务器的密钥？", "Remove this key from Keychain?"),
            isPresented: Binding(get: { deletion != nil }, set: { if !$0 { deletion = nil } }),
            presenting: deletion
          ) { target in
            Button(tr("移除密钥", "Remove key"), role: .destructive) {
              Task {
                do {
                  try await Keychain.shared.remove(target)
                  if savedURL == target { savedURL = nil }
                } catch {
                  c.keychainNotice = tr("移除失败 · ", "Removal failed · ") + error.localizedDescription
                }
              }
            }
          } message: { target in
            Text(
              target.absoluteString
                + tr(" 的当前连接将继续使用原密钥。", " will keep using the current key until disconnected."))
          }
        HStack(spacing: 6) {
          Image(systemName: url?.scheme == "http" ? "exclamationmark.shield" : "lock.shield")
          Text(
            refused && key.isEmpty
              ? tr("密钥验证失败，请重新输入", "Invalid API key. Try again.")
              : url == nil && !address.isEmpty
                ? tr("请输入完整的 HTTP 或 HTTPS 地址", "Enter a full HTTP or HTTPS URL")
                : url?.scheme == "http"
                  ? tr("HTTP 未加密，请仅在可信网络使用", "HTTP is unencrypted. Use a trusted network.")
                  : remember
                    ? tr("验证通过后保存，下次连接自动读取", "Save after verification and reuse on reconnect")
                    : tr("仅本次使用，不更改已存密钥", "Use once without changing the saved key"))
        }.font(.mi(11)).foregroundStyle(.secondary).padding(.leading, 4)
        Button(action: connect) {
          HStack(spacing: 8) {
            Text(tr("连接服务器", "Connect")).font(.mi(14, .semibold))
            Image(systemName: "arrow.right").font(.system(size: 13, weight: .semibold))
          }.frame(maxWidth: .infinity).frame(height: 36)
            .foregroundStyle(.white)
            .background(
              LinearGradient(
                colors: [Preferences.shared.tint, Preferences.shared.tint.opacity(0.78)],
                startPoint: .leading, endPoint: .trailing),
              in: Capsule()
            )
            .shadow(color: Preferences.shared.tint.opacity(valid ? 0.24 : 0), radius: 9, y: 4)
            .opacity(valid ? 1 : 0.47).contentShape(Capsule())
        }.buttonStyle(.plain).disabled(!valid)
      }.card()
      Spacer()
    }
    .task(id: url) {
      savedURL = nil
      checking = false
      guard let target = url else { return }
      checking = true
      defer { if !Task.isCancelled { checking = false } }
      do {
        try await Task.sleep(for: .milliseconds(180))
        let exists = try await Keychain.shared.contains(target)
        if !Task.isCancelled && exists { savedURL = target }
      } catch {
        if !Task.isCancelled {
          c.keychainNotice =
            tr("钥匙串查询失败 · ", "Keychain lookup failed · ") + error.localizedDescription
        }
      }
    }
    .onAppear {
      address = c.endpoint
      focus = c.state.requiresKey ? .secret : .server
    }
  }

  private var modelSettings: some View {
    let models = c.snapshot["models"].list.filter { !$0.name.isEmpty }
    let current =
      c.sample == nil
      ? tr("连接服务器后可用", "Connect to select a model")
      : c.sample?.model.nonempty ?? tr("未加载模型", "No model loaded")
    let sameServer = url == Console.address(c.endpoint)
    return HStack(spacing: 12) {
      Image(systemName: "cube.transparent.fill").font(.system(size: 19))
        .foregroundStyle(Preferences.shared.tint).frame(width: 38, height: 38)
        .background(Preferences.shared.tint.opacity(0.13), in: RoundedRectangle(cornerRadius: 12))
      VStack(alignment: .leading, spacing: 4) {
        Text(tr("当前服务器模型", "Server model")).font(.mi(11, .medium)).foregroundStyle(.secondary)
        Text(current).font(.mi(14, .semibold)).lineLimit(1).truncationMode(.middle).help(current)
      }
      Spacer(minLength: 0)
      Menu {
        ForEach(models, id: \.name) { model in
          if model["status"]["value"].text == "loaded" {
            Button(role: .destructive) {
              control("unload", model.name)
            } label: {
              Label(tr("卸载 ", "Unload ") + model.name, systemImage: "eject")
            }
          } else {
            Button {
              control("load", model.name)
            } label: {
              Label(tr("加载 ", "Load ") + model.name, systemImage: "arrow.down.circle")
            }
          }
        }
      } label: {
        HStack(spacing: 5) {
          Text(tr("切换", "Switch")).font(.mi(12, .semibold))
          Image(systemName: "chevron.up.chevron.down").font(.system(size: 10, weight: .semibold))
        }.padding(.horizontal, 12).frame(height: 30).glassControls()
      }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
        .disabled(!sameServer || models.isEmpty)
        .help(
          !sameServer
            ? tr("请先连接新地址", "Connect to the new server first")
            : models.isEmpty
              ? tr("服务器未提供模型列表", "No models available") : tr("加载或卸载模型", "Load or unload a model"))
    }.card()
  }

  private func field<Content: View>(
    _ title: String, symbol: String, id: Field, @ViewBuilder content: () -> Content
  ) -> some View {
    VStack(alignment: .leading, spacing: 7) {
      Text(title).font(.mi(12, .semibold)).padding(.leading, 4)
      HStack(spacing: 10) {
        Image(systemName: symbol).frame(width: 18).foregroundStyle(
          focus == id ? Preferences.shared.tint : Color.secondary)
        content()
      }.buttonStyle(.plain).textFieldStyle(.plain).font(.mi(13)).autocorrectionDisabled()
        .padding(.horizontal, 14).frame(height: 36)
        .background(
          scheme == .dark ? .black.opacity(0.22) : .white.opacity(0.8),
          in: RoundedRectangle(cornerRadius: 13)
        )
        .overlay(
          RoundedRectangle(cornerRadius: 13).strokeBorder(
            focus == id ? Preferences.shared.tint.opacity(0.8) : .secondary.opacity(0.18),
            lineWidth: focus == id ? 1.5 : 1
          ).allowsHitTesting(false))
    }
  }

  private func connect() {
    guard valid else { return }
    dismiss()
    c.endpoint = address.trimmingCharacters(in: .whitespacesAndNewlines)
    let input = key.trimmingCharacters(in: .whitespacesAndNewlines)
    c.connect(using: remember && input.isEmpty ? nil : input, remember: remember && !input.isEmpty)
  }
}

struct Pricing: View {
  let api: API
  let totals: JSON
  let dismiss: () -> Void
  @State private var prices = Array(repeating: 0.0, count: 4)
  @State private var error = ""
  @State private var reset = false
  let keys = [
    "cost_input_per_million", "cost_output_per_million", "cost_cache_write_per_million",
    "cost_cache_hit_per_million",
  ]
  var body: some View {
    VStack {
      Text(tr("每百万 tokens 价格（美元）", "USD per million tokens")).font(.mi(13, .semibold))
      ForEach(0..<4) { i in
        LabeledContent(
          [
            tr("输入", "Input"), tr("输出", "Output"), tr("缓存写入", "Cache write"),
            tr("缓存命中", "Cache hit"),
          ][i]
        ) {
          TextField("", value: $prices[i], format: .number).frame(width: 130)
        }
      }
      Text(error)
      HStack {
        Button(tr("重置统计", "Reset stats")) { reset = true }.confirmationDialog(
          tr("重置服务器累计统计？", "Reset server statistics?"), isPresented: $reset
        ) {
          Button(tr("重置", "Reset"), role: .destructive) { post("api/totals-reset", [:]) }
        }
        Spacer()
        Button(tr("取消", "Cancel")) { dismiss() }
        Button(tr("保存", "Save")) {
          post("api/pricing", Dictionary(uniqueKeysWithValues: zip(keys, prices)))
        }
        .disabled(prices.contains { $0 < 0 })
      }
    }.padding(24).frame(width: 360).onAppear {
      prices = keys.map { totals[$0].number ?? totals[keys[0]].number ?? 0 }
    }
  }
  func post(_ path: String, _ body: [String: Any]) {
    Task {
      do {
        _ = try await api.get(path, body)
        dismiss()
      } catch { self.error = error.localizedDescription }
    }
  }
}
