import SwiftUI

enum FlueraIcon: String, CaseIterable, Identifiable {
    case sky = "AppIcon"
    case night = "Midnight"
    case sunset = "Sunset"
    case lagoon = "Lagoon"
    case violet = "Violet"
    case mono = "Mono"

    var id: Self { self }
    var alternateName: String? { self == .sky ? nil : rawValue }

    init(alternateName: String?) {
        self = alternateName.flatMap(Self.init(rawValue:)) ?? .sky
    }

    var title: String {
        switch self {
        case .sky: "Céu azul"
        case .night: "Meia-noite"
        case .sunset: "Pôr do sol"
        case .lagoon: "Lagoa"
        case .violet: "Lavanda"
        case .mono: "Grafite"
        }
    }

    fileprivate var skyColors: [Color] {
        let colors: [Int] = switch self {
        case .sky: [0x0445D8, 0x0074FC, 0x34CCFF]
        case .night: [0x090E30, 0x162057, 0x4239AD]
        case .sunset: [0xD72765, 0xFA5840, 0xFFB845]
        case .lagoon: [0x006880, 0x00A996, 0x5CDEB2]
        case .violet: [0x542BC8, 0x8554EF, 0xE79AFF]
        case .mono: [0x15161B, 0x32343A, 0x646873]
        }
        return colors.map(Color.init(hex:))
    }
}

private extension Color {
    init(hex: Int) {
        self.init(red: Double(hex >> 16) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255)
    }
}

struct PaperPlane: View {
    var white = false

    var body: some View {
        Canvas { context, size in
            context.scaleBy(x: size.width / 100, y: size.height / 60)
            let tip = CGPoint(x: 100, y: 0)
            let tail = CGPoint(x: 0, y: 18)
            let fold = CGPoint(x: 19, y: 32)
            let base = CGPoint(x: 15, y: 54)
            let center = CGPoint(x: 26, y: 38)
            let wing = CGPoint(x: 40, y: 58)
            func facet(_ a: CGPoint, _ b: CGPoint, _ start: Int, _ end: Int) {
                var path = Path()
                path.move(to: a)
                path.addLine(to: tip)
                path.addLine(to: b)
                path.closeSubpath()
                context.fill(path, with: .linearGradient(
                    Gradient(colors: [Color(hex: start), Color(hex: end)]),
                    startPoint: a, endPoint: tip
                ))
            }
            facet(base, CGPoint(x: 32, y: 46), white ? 0x768DAA : 0xA83309, white ? 0xE9F4FF : 0xFC7808)
            facet(fold, base, white ? 0xB8CBDD : 0xDC4800, white ? 0xF9FDFF : 0xFFA515)
            facet(tail, fold, white ? 0xF4FCFF : 0xFFAD18, white ? 0xFFFFFF : 0xFFE047)
            facet(center, wing, white ? 0xDCEBFF : 0xFF8000, white ? 0xFFFFFF : 0xFFCC18)
            var edge = Path()
            edge.move(to: tail)
            edge.addLine(to: tip)
            edge.addLine(to: center)
            context.stroke(edge, with: .color(.white.opacity(0.55)), lineWidth: 0.65)
        }
        .aspectRatio(5 / 3, contentMode: .fit)
        .accessibilityHidden(true)
    }
}

struct IconArtwork: View {
    let icon: FlueraIcon

    var body: some View {
        GeometryReader { proxy in
            let side = proxy.size.width
            ZStack {
                LinearGradient(colors: icon.skyColors, startPoint: .topLeading, endPoint: .bottomTrailing)
                Canvas { context, _ in
                    context.scaleBy(x: side / 100, y: side / 100)
                    var trail = Path()
                    trail.move(to: CGPoint(x: -3, y: 88))
                    trail.addCurve(to: CGPoint(x: 26, y: 69), control1: CGPoint(x: 13, y: 87), control2: CGPoint(x: 21, y: 78))
                    context.stroke(trail, with: .color(.white.opacity(0.95)), style: StrokeStyle(lineWidth: 2.8, lineCap: .round, dash: [0.2, 6.7]))
                    if icon == .night {
                        for (x, y) in [(18, 23), (30, 16), (64, 80), (81, 68), (51, 24), (90, 48)] {
                            context.fill(Path(ellipseIn: CGRect(x: CGFloat(x), y: CGFloat(y), width: 1.8, height: 1.8)), with: .color(.white))
                        }
                    }
                }
                PaperPlane(white: icon != .sky && icon != .night)
                    .frame(width: side * 0.76)
                    .rotationEffect(.degrees(-9))
                    .offset(x: side * 0.02, y: -side * 0.025)
                    .shadow(color: .black.opacity(0.2), radius: side * 0.034, y: side * 0.039)
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityHidden(true)
    }
}
