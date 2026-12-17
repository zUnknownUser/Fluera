import SwiftUI

struct AppIconPicker: View {
    let current: FlueraIcon
    @State private var selection: FlueraIcon?
    @State private var applying = false
    @State private var failed = false
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var icons: [FlueraIcon] { FlueraIcon.allCases }
    private var selected: FlueraIcon { selection ?? current }
    private var index: Int { icons.firstIndex(of: selected) ?? 0 }

    var body: some View {
        VStack(spacing: 14) {
            Text("\(index + 1) de \(icons.count)")
                .font(.system(.subheadline, design: .rounded, weight: .semibold))
                .foregroundStyle(.secondary)
                .monospacedDigit()
                .contentTransition(.numericText())
            GeometryReader { proxy in
                let side = min(118, proxy.size.width * 0.42)
                ScrollView(.horizontal) {
                    HStack(spacing: 26) {
                        ForEach(icons) { option in
                            IconArtwork(icon: option)
                                .frame(width: side, height: side)
                                .clipShape(.rect(cornerRadius: side * 0.23))
                                .shadow(color: .black.opacity(0.16), radius: 7, y: 5)
                                .onTapGesture { select(option) }
                                .id(option)
                                .scrollTransition(.interactive, axis: .horizontal) { [reduceMotion] view, phase in
                                    let distance = reduceMotion ? 0 : phase.value
                                    return view
                                        .scaleEffect(1 - 0.24 * abs(distance))
                                        .rotationEffect(.degrees(16 * distance))
                                        .blur(radius: 2 * abs(distance))
                                        .offset(y: 19 * distance)
                                }
                        }
                    }
                    .scrollTargetLayout()
                }
                .safeAreaPadding(.horizontal, (proxy.size.width - side) / 2)
                .scrollIndicators(.hidden)
                .scrollClipDisabled()
                .scrollTargetBehavior(.viewAligned)
                .scrollPosition(id: $selection, anchor: .center)
                .frame(height: proxy.size.height)
                .onAppear { selection = current }
            }
            .frame(height: 168)
            .clipped()
            .padding(.horizontal, -20)
            .accessibilityHidden(true)

            HStack {
                arrow(forward: false)
                Text(selected.title)
                    .font(.system(.title2, design: .rounded, weight: .bold))
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                    .accessibilityValue("\(index + 1) de \(icons.count)")
                    .accessibilityAdjustableAction { direction in
                        step(direction == .increment ? 1 : -1)
                    }
                arrow(forward: true)
            }
            Group {
                if !UIApplication.shared.supportsAlternateIcons {
                    Text("A troca de ícone não está disponível neste aparelho.")
                } else if failed {
                    Text("Não foi possível trocar o ícone. Tente novamente.").foregroundStyle(.red)
                } else {
                    Text("Escolha como o Fluera aparece na tela de início do iPhone.")
                }
            }
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
            if current == selected {
                Label("Ícone atual", systemImage: "checkmark.circle.fill")
                    .font(.headline)
                    .foregroundStyle(.blue)
                    .frame(maxWidth: .infinity, minHeight: 54)
                    .background(.blue.opacity(0.1), in: Capsule())
            } else {
                Button {
                    apply(selected)
                } label: {
                    HStack {
                        if applying { ProgressView().tint(.white) }
                        Text("Ativar ícone").font(.headline)
                    }
                    .frame(maxWidth: .infinity, minHeight: 40)
                }
                .buttonStyle(.borderedProminent)
                .buttonBorderShape(.capsule)
                .disabled(!UIApplication.shared.supportsAlternateIcons)
            }
        }
        .disabled(applying)
        .interactiveDismissDisabled(applying)
    }

    private func arrow(forward: Bool) -> some View {
        Button { step(forward ? 1 : -1) } label: {
            Image(systemName: forward ? "chevron.right" : "chevron.left")
                .font(.headline)
                .frame(width: 44, height: 44)
                .background(.quaternary, in: Circle())
        }
        .disabled(forward ? index == icons.count - 1 : index == 0)
        .accessibilityLabel(forward ? "Próximo ícone" : "Ícone anterior")
    }

    private func step(_ delta: Int) {
        guard icons.indices.contains(index + delta) else { return }
        select(icons[index + delta])
    }

    private func select(_ icon: FlueraIcon) {
        failed = false
        withAnimation(reduceMotion ? nil : .snappy(duration: 0.32)) { selection = icon }
    }

    private func apply(_ icon: FlueraIcon) {
        guard !applying, icon != current else { return }
        applying = true
        failed = false
        Task {
            defer { applying = false }
            do {
                try await UIApplication.shared.setAlternateIconName(icon.alternateName)
                dismiss()
            } catch {
                failed = true
            }
        }
    }
}
