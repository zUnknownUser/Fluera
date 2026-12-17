import SwiftUI

enum FlueraTheme: String, CaseIterable, Identifiable {
    case light, dark, system

    static let key = "fluera.appearance"
    var id: Self { self }

    var scheme: ColorScheme? {
        switch self {
        case .light: .light
        case .dark: .dark
        case .system: nil
        }
    }

    var title: String {
        switch self {
        case .light: "Claro"
        case .dark: "Escuro"
        case .system: "Sistema"
        }
    }

    var symbol: String {
        switch self {
        case .light: "sun.max.fill"
        case .dark: "moon.fill"
        case .system: "circle.lefthalf.filled"
        }
    }
}

struct FlueraPresentation: ViewModifier {
    @AppStorage(FlueraTheme.key) private var theme = FlueraTheme.system
    @State private var opening = true

    func body(content: Content) -> some View {
        content
            .preferredColorScheme(theme.scheme)
            .overlay {
                if opening {
                    LaunchFlight(opening: $opening)
                        .ignoresSafeArea()
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                        .transition(.opacity)
                }
            }
    }
}

private struct LaunchFlight: View {
    @Binding var opening: Bool
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var flying = false

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            let size = min(140, width * 0.34, proxy.size.height * 0.28)
            let arrived = flying || reduceMotion
            ZStack {
                Color(.launchBlue)
                LinearGradient(colors: [.clear, .cyan.opacity(0.55)], startPoint: .center, endPoint: .bottom)
                VStack(spacing: 10) {
                    PaperPlane()
                        .frame(width: size)
                        .shadow(color: .black.opacity(0.14), radius: 9, y: 6)
                        .rotationEffect(.degrees(arrived ? -5 : 13))
                        .offset(x: arrived ? 0 : -width / 2 - size, y: arrived ? 0 : size * 0.68)
                        .background {
                            FlightTrail()
                                .trim(from: 0, to: arrived ? 1 : 0)
                                .stroke(.white.opacity(0.95), style: StrokeStyle(lineWidth: 3, lineCap: .round, dash: [0.2, 8]))
                                .frame(width: width * 0.5 - size * 0.34, height: size * 0.46)
                                .offset(x: -width * 0.25 - size * 0.17, y: size * 0.32)
                        }
                    Text("fluera")
                        .font(.system(size: size * 0.42, weight: .black, design: .rounded))
                        .tracking(-2)
                        .foregroundStyle(.white)
                        .opacity(arrived ? 1 : 0)
                        .offset(y: arrived ? 0 : 10)
                }
            }
        }
        .task(id: phase) {
            guard phase == .active, !flying else { return }
            if reduceMotion {
                withAnimation(.easeOut(duration: 0.15)) { opening = false }
                return
            }
            // Comece depois do primeiro quadro ativo, mesmo em uma abertura a frio.
            do { try await Task.sleep(for: .milliseconds(70)) } catch { return }
            withAnimation(.easeOut(duration: 0.58), completionCriteria: .removed) {
                flying = true
            } completion: {
                withAnimation(.easeOut(duration: 0.22).delay(0.16)) { opening = false }
            }
        }
    }
}

struct FlightTrail: Shape {
    func path(in rect: CGRect) -> Path {
        let w = rect.width, h = rect.height
        var path = Path()
        path.move(to: CGPoint(x: 0, y: h))
        path.addCurve(to: CGPoint(x: w * 0.61, y: h * 0.24),
                      control1: CGPoint(x: w * 0.4, y: h), control2: CGPoint(x: w * 0.68, y: h * 0.63))
        path.addCurve(to: CGPoint(x: w * 0.43, y: h * 0.46),
                      control1: CGPoint(x: w * 0.56, y: -h * 0.12), control2: CGPoint(x: w * 0.38, y: h * 0.08))
        path.addCurve(to: CGPoint(x: w, y: h * 0.26),
                      control1: CGPoint(x: w * 0.5, y: h * 0.95), control2: CGPoint(x: w * 0.87, y: h * 0.55))
        return path
    }
}
