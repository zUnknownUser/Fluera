import SwiftUI

struct ThemePicker: View {
    @AppStorage(FlueraTheme.key) private var theme = FlueraTheme.system
    @Namespace private var highlight
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize

    private var caption: String {
        switch theme {
        case .light: "O Fluera fica sempre no modo claro."
        case .dark: "O Fluera fica sempre no modo escuro."
        case .system: "O Fluera acompanha a aparência do iPhone."
        }
    }

    var body: some View {
        VStack(spacing: 18) {
            ThemeLandscape(night: (theme.scheme ?? scheme) == .dark)
                .frame(height: 170)
                .clipShape(.rect(cornerRadius: 22))
                .accessibilityHidden(true)
            let layout = typeSize >= .xxLarge ? AnyLayout(VStackLayout()) : AnyLayout(HStackLayout(spacing: 0))
            layout {
                ForEach(FlueraTheme.allCases) { option in
                    Button {
                        withAnimation(reduceMotion ? nil : .snappy(duration: 0.33)) { theme = option }
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: option.symbol)
                                .foregroundStyle(option == theme ? accent : .secondary)
                                .accessibilityHidden(true)
                            Text(option.title)
                                .font(.system(.subheadline, design: .rounded, weight: .semibold))
                                .minimumScaleFactor(0.8)
                        }
                        .frame(maxWidth: .infinity, minHeight: 46)
                        .background {
                            if theme == option {
                                Capsule()
                                    .fill(.background)
                                    .overlay(Capsule().strokeBorder(accent.opacity(0.6), lineWidth: 1.5))
                                    .shadow(color: accent.opacity(0.25), radius: 6)
                                    .matchedGeometryEffect(id: "selection", in: highlight)
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(option == theme ? .isSelected : [])
                }
            }
            .padding(4)
            .background(.quaternary, in: RoundedRectangle(cornerRadius: 27))
            Text(caption)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
    }

    private var accent: Color {
        switch theme {
        case .light: .orange
        case .dark: .indigo
        case .system: .blue
        }
    }
}

private struct ThemeLandscape: View {
    let night: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { proxy in
            let w = proxy.size.width, h = proxy.size.height
            let dark = night && !reduceMotion
            ZStack {
                LinearGradient(
                    colors: night ? [Color(red: 0.03, green: 0.07, blue: 0.31), .indigo] :
                                    [Color(red: 0.08, green: 0.54, blue: 1), .cyan.opacity(0.28)],
                    startPoint: .top, endPoint: .bottom
                )
                Canvas { context, _ in
                    for i in 1...26 {
                        let x = CGFloat((i * 73) % 101) / 101 * w
                        let y = CGFloat((i * i * 37) % 83) / 124 * h
                        context.fill(Path(ellipseIn: CGRect(x: x, y: y, width: 2.5, height: 2.5)), with: .color(.white))
                    }
                }
                .opacity(night ? 0.85 : 0)
                Image(systemName: night ? "moon.stars.fill" : "sun.max.fill")
                    .font(.system(size: 50))
                    .foregroundStyle(night ? .white : .yellow)
                    .shadow(color: .yellow.opacity(night ? 0.15 : 0.65), radius: 12)
                    .contentTransition(reduceMotion ? .identity : .symbolEffect(.replace))
                    .position(x: w * (dark ? 0.2 : 0.8), y: 48)
                ForEach(0..<3) { index in
                    Image(systemName: "cloud.fill")
                        .font(.system(size: [32, 20, 44][index]))
                        .foregroundStyle(.white.opacity(night ? 0.16 : 0.89))
                        .position(x: w * [0.09, 0.53, 0.92][index] + (dark ? 24 : 0), y: [40, 26, 90][index])
                }
                FlightTrail()
                    .stroke(.white.opacity(0.9), style: StrokeStyle(lineWidth: 2.4, lineCap: .round, dash: [0.1, 6]))
                    .frame(width: w * 0.27, height: 28)
                    .position(x: w * (dark ? 0.34 : 0.165), y: 93)
                PaperPlane()
                    .frame(width: 80)
                    .rotationEffect(.degrees(dark ? -8 : 0))
                    .position(x: w * (dark ? 0.55 : 0.38), y: 67)
                ForEach(0..<3) { index in
                    let t = CGFloat(index)
                    Path { path in
                        path.move(to: CGPoint(x: 0, y: h - 46 + 16 * t))
                        path.addCurve(to: CGPoint(x: w, y: h - 39 + t * 11),
                                      control1: CGPoint(x: 0.37 * w, y: h - 88 + t * 28),
                                      control2: CGPoint(x: 0.57 * w, y: h + 10 - t * 9))
                        path.addLine(to: CGPoint(x: w, y: h))
                        path.addLine(to: CGPoint(x: 0, y: h))
                        path.closeSubpath()
                    }
                    .fill(Color(hue: night ? 0.63 : 0.38 + t * 0.035,
                                saturation: 0.46 + t * 0.18, brightness: (night ? 0.52 : 0.92) - t * 0.13))
                }
            }
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.42), value: night)
    }
}
