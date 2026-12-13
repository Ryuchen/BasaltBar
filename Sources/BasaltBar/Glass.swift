import SwiftUI

let ember = Color(red: 1, green: 0.48, blue: 0.24)
let basalt = Color(red: 0.055, green: 0.075, blue: 0.13)
let glacier = Color(red: 0.26, green: 0.68, blue: 1)
let jade = Color(red: 0.12, green: 0.82, blue: 0.68)

struct PanelBackground: View {
  @Environment(\.colorScheme) var scheme
  @Environment(\.accessibilityReduceTransparency) var opaque
  var body: some View {
    let dark = scheme == .dark
    ZStack {
      if opaque {
        (dark ? basalt : .white)
      } else {
        Rectangle().fill(.ultraThinMaterial)
        (dark ? basalt : Color(red: 0.91, green: 0.94, blue: 0.99)).opacity(0.65)
        RadialGradient(
          colors: [Preferences.shared.tint.opacity(0.29), .clear], center: .topLeading,
          startRadius: 0,
          endRadius: 340)
        RadialGradient(
          colors: [jade.opacity(0.18), .clear], center: .trailing, startRadius: 0, endRadius: 260)
        RadialGradient(
          colors: [Preferences.shared.tint.opacity(0.16), .clear], center: .bottomLeading,
          startRadius: 0,
          endRadius: 300)
      }
    }
  }
}

struct Surface: ViewModifier {
  @Environment(\.colorScheme) var scheme
  @Environment(\.accessibilityReduceTransparency) var opaque
  func body(content: Content) -> some View {
    let dark = scheme == .dark
    let shape = RoundedRectangle(cornerRadius: 19, style: .continuous)
    content.background {
      shape.fill(opaque ? (dark ? basalt : .white) : .white.opacity(dark ? 0.065 : 0.56))
        .overlay(
          shape.strokeBorder(
            LinearGradient(
              colors: [
                .white.opacity(dark ? 0.26 : 0.95), .white.opacity(0.03), .white.opacity(0.16),
              ], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 0.8)
        )
        .shadow(color: .black.opacity(0.045), radius: 5, y: 2)
    }
  }
}

extension View {
  func card() -> some View { padding(.horizontal, 14).padding(.vertical, 12).modifier(Surface()) }

  @ViewBuilder func glassControls() -> some View {
    if #available(macOS 26, *) {
      self.modifier(GlassToolbar())
    } else {
      self.background(.regularMaterial, in: Capsule())
    }
  }
}

struct Brand: View {
  var body: some View {
    ZStack {
      ForEach(0..<6) { i in
        Image(systemName: "hexagon.fill").foregroundStyle(ember.gradient)
          .offset(y: -9).rotationEffect(.degrees(Double(i) * 60))
      }
      Image(systemName: "hexagon.fill").foregroundStyle(.orange.gradient)
    }.font(.system(size: 9)).frame(width: 30, height: 30)
      .shadow(color: ember.opacity(0.25), radius: 5)
  }
}

struct Usage: View {
  let fraction: Double
  let tint: Color
  @Environment(\.accessibilityReduceMotion) var reduce
  var body: some View {
    GeometryReader { geo in
      Capsule().fill(.secondary.opacity(0.15)).overlay(alignment: .leading) {
        Capsule().fill(
          LinearGradient(
            colors: [tint.opacity(0.65), tint], startPoint: .leading, endPoint: .trailing)
        )
        .frame(width: geo.size.width * min(1, max(0, fraction)))
        .animation(reduce ? nil : .smooth(duration: 0.45), value: fraction)
      }
    }.frame(height: 5)
  }
}

@available(macOS 26, *)
private struct GlassToolbar: ViewModifier {
  @Environment(\.colorScheme) var scheme
  func body(content: Content) -> some View {
    content.foregroundStyle(scheme == .dark ? Color.white : Color.black.opacity(0.82))
      .glassEffect(.regular.interactive(), in: .capsule)
      .background(.white.opacity(scheme == .dark ? 0.09 : 0.48), in: Capsule())
      .overlay(Capsule().strokeBorder(.white.opacity(0.28), lineWidth: 0.8).allowsHitTesting(false))
  }
}

extension Font {
  static func mi(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
    let name: String
    switch weight {
    case .bold: name = "MiSans-Bold"
    case .semibold: name = "MiSans-Semibold"
    case .medium: name = "MiSans-Medium"
    default: name = "MiSans-Regular"
    }
    return NSFont(name: name, size: size) == nil
      ? .system(size: size, weight: weight) : .custom(name, fixedSize: size)
  }
}

struct StepControl: View {
  let count: Int
  @Binding var index: Int
  let label: String
  var body: some View {
    if count > 1 {
      HStack(spacing: 4) {
        Button {
          index = (index + count - 1) % count
        } label: {
          Image(systemName: "chevron.left").frame(width: 22, height: 20).contentShape(Rectangle())
        }.help(tr("上一个", "Previous ") + label)
        Text("\(index+1)/\(count)").font(.mi(11, .medium)).monospacedDigit().fixedSize()
        Button {
          index = (index + 1) % count
        } label: {
          Image(systemName: "chevron.right").frame(width: 22, height: 20).contentShape(Rectangle())
        }.help(tr("下一个", "Next ") + label)
      }.buttonStyle(.plain).background(.primary.opacity(0.06), in: Capsule())
    }
  }
}
