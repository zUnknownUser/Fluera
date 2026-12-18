import SwiftUI

struct ModuleCarousel: View {
    let availableSize: CGSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.colorScheme) private var colorScheme
    @State private var leadingIndex: Int? = 0

    static let modules = HomeModule.allCases
    private let spacing: CGFloat = 14
    private var singleColumn: Bool { typeSize >= .xxLarge || availableSize.width < 360 }
    private var contentWidth: CGFloat { max(1, min(availableSize.width, 620) - 40) }
    private var cardWidth: CGFloat { min(360, contentWidth * 0.82) }
    private var cardHeight: CGFloat { max(240, min(320, availableSize.height * 0.38)) }
    private var position: Int { max(0, min(leadingIndex ?? 0, Self.modules.count - 1)) }

    var body: some View {
        VStack(spacing: 14) {
            HStack(spacing: 0) {
                Text("Seus módulos")
                    .font(.system(.title2, design: .rounded, weight: .bold))
                    .foregroundStyle(colorScheme == .dark ? Color.white : Color(red: 0.05, green: 0.12, blue: 0.23))
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 4)
                if !singleColumn {
                    arrow(forward: false)
                    arrow(forward: true)
                }
            }

            if singleColumn {
                ForEach(Self.modules, id: \.self) { module in
                    card(module, height: 240)
                }
            } else {
                carousel
                pagination
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 16)
        .padding(.bottom, 16)
    }

    private var carousel: some View {
        ScrollView(.horizontal) {
            LazyHStack(spacing: spacing) {
                ForEach(Self.modules.indices, id: \.self) { index in
                    card(Self.modules[index], height: cardHeight)
                        .frame(width: cardWidth)
                        .scrollTransition(.interactive, axis: .horizontal) { [reduceMotion] content, phase in
                            content.scaleEffect(reduceMotion || phase.isIdentity ? 1 : 0.96)
                        }
                }
            }
            .scrollTargetLayout()
            .padding(.trailing, max(0, contentWidth - cardWidth))
        }
        .scrollIndicators(.hidden)
        .scrollTargetBehavior(.viewAligned)
        .scrollPosition(id: $leadingIndex, anchor: .leading)
    }

    private var pagination: some View {
        HStack(spacing: 12) {
            Text("Módulo \(position + 1) de \(Self.modules.count)")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
            Spacer()
            HStack(spacing: 6) {
                ForEach(Self.modules.indices, id: \.self) { index in
                    Capsule()
                        .fill(index == position ? Color.blue : Color.secondary.opacity(0.3))
                        .frame(width: index == position ? 24 : 7, height: 7)
                }
            }
            .animation(reduceMotion ? nil : .snappy, value: position)
            .accessibilityHidden(true)
        }
        .accessibilityHint("Use as setas ou deslize para explorar.")
    }

    private func arrow(forward: Bool) -> some View {
        let next = position + (forward ? 1 : -1)
        let enabled = Self.modules.indices.contains(next)
        return Button {
            withAnimation(reduceMotion ? nil : .snappy(duration: 0.35)) {
                leadingIndex = next
            }
        } label: {
            Image(systemName: forward ? "chevron.right" : "chevron.left")
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(enabled ? Color.blue : Color.secondary.opacity(0.5))
                .frame(width: 40, height: 40)
                .background(enabled ? Color.blue.opacity(0.11) : Color.secondary.opacity(0.09), in: Circle())
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .disabled(!enabled)
        .accessibilityLabel(forward ? "Próximo módulo" : "Módulo anterior")
    }

    private func accessibleCardContent(_ module: HomeModule) -> some View {
        VStack(spacing: 0) {
            GeometryReader { proxy in
                Image(module.artwork)
                    .resizable()
                    .scaledToFill()
                    .frame(width: proxy.size.width, height: 180)
                    .clipped()
                    .accessibilityHidden(true)
            }
            .frame(height: 180)
            VStack(alignment: .leading, spacing: 8) {
                Text(module.title)
                    .font(.system(.title2, design: .rounded, weight: .bold))
                    .fixedSize(horizontal: false, vertical: true)
                Text(module == .conversation ? "B1 · 3–5 min" : module.availability)
                    .font(.subheadline)
                Text(module == .conversation ? "Você perdeu seu voo" : "Ver detalhes")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Color.white.opacity(0.86))
            }
            .foregroundStyle(.white)
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(red: 0.02, green: 0.05, blue: 0.12))
        }
    }


    private func card(_ module: HomeModule, height: CGFloat) -> some View {
        let shape = RoundedRectangle(cornerRadius: 26, style: .continuous)
        return NavigationLink(value: module) {
            Group {
                if singleColumn {
                    accessibleCardContent(module)
                } else {
                    VStack(alignment: .leading, spacing: 12) {
                        Text(module == .conversation ? "B1 · 3–5 min" : module.availability)
                            .font(.caption.weight(.bold))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(Color.black.opacity(0.65), in: Capsule())
                        Spacer(minLength: 24)
                        HStack(alignment: .bottom, spacing: 12) {
                            VStack(alignment: .leading, spacing: 5) {
                                Text(module.title)
                                    .font(.system(.title2, design: .rounded, weight: .bold))
                                    .fixedSize(horizontal: false, vertical: true)
                                Text(module == .conversation ? "Você perdeu seu voo" : "Ver detalhes")
                                    .font(.subheadline.weight(.medium))
                                    .foregroundStyle(Color.white.opacity(0.86))
                            }
                            Spacer(minLength: 0)
                            Image(systemName: "arrow.up.right")
                                .font(.system(size: 15, weight: .bold))
                                .frame(width: 40, height: 40)
                                .background(Color.white.opacity(0.2), in: Circle())
                                .accessibilityHidden(true)
                        }
                    }
                    .foregroundStyle(.white)
                    .padding(18)
                    .frame(maxWidth: .infinity, minHeight: height, alignment: .bottomLeading)
                    .background {
                        Image(module.artwork)
                            .resizable()
                            .scaledToFill()
                            .overlay {
                                LinearGradient(stops: [
                                    .init(color: .clear, location: 0.2),
                                    .init(color: Color(red: 0.02, green: 0.05, blue: 0.12).opacity(0.3), location: 0.55),
                                    .init(color: Color(red: 0.02, green: 0.05, blue: 0.12).opacity(0.96), location: 1)
                                ], startPoint: .top, endPoint: .bottom)
                            }
                    }
                }
            }
            .clipShape(shape)
            .overlay(shape.stroke(Color.white.opacity(0.22), lineWidth: 1))
            .contentShape(shape)
        }
        .buttonStyle(CarouselPressStyle(reduceMotion: reduceMotion))
        .accessibilityLabel(module == .conversation ? "Conversação, você perdeu seu voo" : "\(module.title), \(module.availability)")
        .accessibilityHint("Mostra detalhes. \(module.summary)")
    }
}

private struct CarouselPressStyle: ButtonStyle {
    let reduceMotion: Bool
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.98 : 1)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: configuration.isPressed)
    }
}
