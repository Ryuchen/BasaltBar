import SwiftUI

@Observable final class Preferences {
  static let shared = Preferences()
  private let defaults: UserDefaults
  var language: String { didSet { defaults.set(language, forKey: "language") } }
  var appearance: String { didSet { defaults.set(appearance, forKey: "appearance") } }
  var accent: String { didSet { defaults.set(accent, forKey: "accent") } }

  init(defaults: UserDefaults = .standard) {
    self.defaults = defaults
    language = defaults.string(forKey: "language") ?? "zh"
    appearance = defaults.string(forKey: "appearance") ?? "system"
    accent = defaults.string(forKey: "accent") ?? "blue"
  }

  var english: Bool {
    language == "en"
      || (language == "system" && !(Locale.preferredLanguages.first ?? "zh").hasPrefix("zh"))
  }
  var tint: Color {
    switch accent {
    case "mint": .teal
    case "purple": .purple
    case "orange": .orange
    default: .blue
    }
  }
}

func tr(_ zh: String, _ en: String) -> String { Preferences.shared.english ? en : zh }

func localizedStatus(_ status: String) -> String {
  guard Preferences.shared.english else { return status }
  return [
    "空闲": "Idle", "预填充": "Prefill", "生成中": "Decoding", "加载中": "Loading",
    "离线": "Offline", "需要密钥": "API key required", "连接中": "Connecting",
    "地址无效": "Invalid URL",
  ][status] ?? status
}

struct AppearanceSettings: View {
  @Bindable private var prefs = Preferences.shared
  var body: some View {
    VStack(spacing: 10) {
      HStack {
        Label(tr("语言", "Language"), systemImage: "globe")
        Spacer()
        Picker("", selection: $prefs.language) {
          Text(tr("系统", "Auto")).tag("system")
          Text("简体中文").tag("zh")
          Text("English").tag("en")
        }.labelsHidden().pickerStyle(.segmented).frame(width: 248)
      }
      Divider()
      HStack {
        Label(tr("外观", "Theme"), systemImage: "circle.lefthalf.filled")
        Spacer()
        Picker("", selection: $prefs.appearance) {
          Text(tr("系统", "Auto")).tag("system")
          Text(tr("浅色", "Light")).tag("light")
          Text(tr("深色", "Dark")).tag("dark")
        }.labelsHidden().pickerStyle(.segmented).frame(width: 248)
      }
      Divider()
      HStack(spacing: 13) {
        Label(tr("强调色", "Accent"), systemImage: "paintpalette")
        Spacer()
        swatch("blue", .blue, tr("海蓝", "Blue"))
        swatch("mint", .teal, tr("青绿", "Teal"))
        swatch("purple", .purple, tr("紫罗兰", "Violet"))
        swatch("orange", .orange, tr("琥珀", "Amber"))
      }
    }.font(.mi(12, .medium)).card()
  }

  private func swatch(_ id: String, _ color: Color, _ title: String) -> some View {
    Button {
      prefs.accent = id
    } label: {
      Circle().fill(color.gradient).frame(width: 21, height: 21)
        .overlay {
          if prefs.accent == id {
            Image(systemName: "checkmark").font(.system(size: 10, weight: .bold)).foregroundStyle(
              .white)
          }
        }
        .padding(2).overlay(Circle().stroke(prefs.accent == id ? color : .clear, lineWidth: 1.5))
    }.buttonStyle(.plain).help(title).accessibilityLabel(title)
      .accessibilityAddTraits(prefs.accent == id ? .isSelected : [])
  }
}
