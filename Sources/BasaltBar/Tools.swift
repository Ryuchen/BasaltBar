import SwiftUI

struct Connection: View {
  @ObservedObject var c: Console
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
    saved && remember ? "已保存，留空沿用或输入新密钥" : "输入 API 密钥"
  }
  @FocusState private var focus: Field?
  @Environment(\.colorScheme) var scheme
  private enum Field { case server, secret }
  private var url: URL? { Console.address(address) }
  private var refused: Bool { c.status == "需要密钥" && c.hasKey && url == Console.address(c.endpoint) }
  private var valid: Bool {
    !checking && url != nil
      && (c.status != "需要密钥" || url != Console.address(c.endpoint)
        || !key.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        || (remember && saved && !refused))
  }

  var body: some View {
    VStack(spacing: 0) {
      Spacer()
      ZStack {
        ForEach(0..<3) { i in
          Circle().stroke(glacier.opacity(0.22 - Double(i) * 0.065), lineWidth: 1)
            .frame(width: 82 + CGFloat(i) * 23, height: 82 + CGFloat(i) * 23)
        }
        Image(systemName: "key.fill").font(.system(size: 29, weight: .medium))
          .foregroundStyle(.white).shadow(color: .indigo.opacity(0.3), radius: 3, y: 2)
          .frame(width: 68, height: 68)
          .background(
            LinearGradient(
              colors: [.cyan, glacier, .blue, .indigo], startPoint: .topLeading,
              endPoint: .bottomTrailing), in: Circle()
          )
          .overlay(Circle().strokeBorder(.white.opacity(0.6), lineWidth: 1))
          .shadow(color: glacier.opacity(0.38), radius: 16, y: 7)
      }.frame(height: 116)
      Text(c.status == "需要密钥" ? "验证 API 密钥" : "连接 Basalt").font(.mi(24, .semibold)).padding(
        .top, 13)
      Text(refused ? "密钥验证失败，请重新输入" : "输入推理服务地址和访问凭据")
        .font(.mi(13)).foregroundStyle(refused ? Color.red : Color.secondary).padding(.top, 6)
      VStack(alignment: .leading, spacing: 18) {
        field("服务器地址", symbol: "server.rack", id: .server) {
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
            .help("清空地址")
          }
        }
        field("API 密钥", symbol: "lock", id: .secret) {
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
          }.help(revealed ? "隐藏密钥" : "显示密钥")
        }
        HStack {
          Toggle("存入本机钥匙串", isOn: $remember).toggleStyle(.switch).controlSize(.small)
          Spacer()
          if saved {
            Button("移除已存密钥", role: .destructive) { deletion = url }
              .buttonStyle(.plain).foregroundStyle(.red)
          }
        }.font(.mi(12, .medium)).padding(.horizontal, 4)
          .confirmationDialog(
            "从本机钥匙串移除此服务器的密钥？",
            isPresented: Binding(get: { deletion != nil }, set: { if !$0 { deletion = nil } }),
            presenting: deletion
          ) { target in
            Button("移除密钥", role: .destructive) {
              Task {
                do {
                  try await Keychain.shared.remove(target)
                  if savedURL == target { savedURL = nil }
                } catch { c.keychainNotice = "移除失败 · " + error.localizedDescription }
              }
            }
          } message: { target in
            Text(target.absoluteString + " 的当前连接将继续使用原密钥。")
          }
        HStack(spacing: 6) {
          Image(systemName: url?.scheme == "http" ? "exclamationmark.shield" : "lock.shield")
          Text(
            url == nil && !address.isEmpty
              ? "请输入完整的 HTTP 或 HTTPS 地址"
              : url?.scheme == "http"
                ? "HTTP 未加密，请仅在可信网络使用" : remember ? "验证通过后保存，下次连接自动读取" : "仅本次使用，不更改已存密钥")
        }.font(.mi(11)).foregroundStyle(.secondary).padding(.leading, 4)
        Button(action: connect) {
          HStack(spacing: 8) {
            Text("连接服务器").font(.mi(14, .semibold))
            Image(systemName: "arrow.right").font(.system(size: 13, weight: .semibold))
          }.frame(maxWidth: .infinity).frame(height: 45)
            .foregroundStyle(.white)
            .background(
              LinearGradient(colors: [.blue, .indigo], startPoint: .leading, endPoint: .trailing),
              in: Capsule()
            )
            .shadow(color: Color.blue.opacity(valid ? 0.24 : 0), radius: 9, y: 4)
            .opacity(valid ? 1 : 0.47).contentShape(Capsule())
        }.buttonStyle(.plain).disabled(!valid)
      }.padding(20).modifier(Surface()).padding(.top, 26)
      Spacer()
    }.padding(.horizontal, 16)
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
          if !Task.isCancelled { c.keychainNotice = "钥匙串查询失败 · " + error.localizedDescription }
        }
      }
      .onAppear {
        address = c.endpoint
        focus = c.status == "需要密钥" ? .secret : .server
      }
  }

  private func field<Content: View>(
    _ title: String, symbol: String, id: Field, @ViewBuilder content: () -> Content
  ) -> some View {
    VStack(alignment: .leading, spacing: 7) {
      Text(title).font(.mi(12, .semibold)).padding(.leading, 4)
      HStack(spacing: 10) {
        Image(systemName: symbol).frame(width: 18).foregroundStyle(
          focus == id ? Color.blue : Color.secondary)
        content()
      }.buttonStyle(.plain).textFieldStyle(.plain).font(.mi(13)).autocorrectionDisabled()
        .padding(.horizontal, 14).frame(height: 46)
        .background(
          scheme == .dark ? .black.opacity(0.22) : .white.opacity(0.8),
          in: RoundedRectangle(cornerRadius: 13)
        )
        .overlay(
          RoundedRectangle(cornerRadius: 13).strokeBorder(
            focus == id ? Color.blue.opacity(0.8) : .secondary.opacity(0.18),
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
      Text("每百万 tokens 价格（美元）").font(.mi(13, .semibold))
      ForEach(0..<4) { i in
        LabeledContent(["输入", "输出", "缓存写入", "缓存命中"][i]) {
          TextField("", value: $prices[i], format: .number).frame(width: 130)
        }
      }
      Text(error)
      HStack {
        Button("重置统计") { reset = true }.confirmationDialog("重置服务器累计统计？", isPresented: $reset) {
          Button("重置", role: .destructive) { post("api/totals-reset", [:]) }
        }
        Spacer()
        Button("取消") { dismiss() }
        Button("保存") { post("api/pricing", Dictionary(uniqueKeysWithValues: zip(keys, prices))) }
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
