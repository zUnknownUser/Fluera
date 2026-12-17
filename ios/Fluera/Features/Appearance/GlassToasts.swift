import SwiftUI
import Combine

enum ProfileNotice: Equatable {
    case created, saved, deleted, iconChanged

    var title: String {
        switch self {
        case .created: "Perfil criado"
        case .saved: "Perfil atualizado"
        case .deleted: "Perfil excluído"
        case .iconChanged: "Ícone alterado"
        }
    }

    var message: String {
        switch self {
        case .created: "Seu perfil está pronto para usar."
        case .saved: "Suas alterações foram salvas."
        case .deleted: "Sua conta de login continua ativa."
        case .iconChanged: "Confira na tela de início."
        }
    }
}

struct GlassToasts: View {
    let events: PassthroughSubject<ProfileNotice, Never>
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @State private var stack: [Entry] = []

    private struct Entry: Identifiable {
        let id = UUID()
        let notice: ProfileNotice
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            ForEach(stack) { entry in
                let depth = CGFloat(stack.count - 1 - (stack.firstIndex { $0.id == entry.id } ?? 0))
                toast(entry.notice)
                    .scaleEffect(1 - depth * 0.06, anchor: .bottom)
                    .offset(y: depth * 7)
                    .opacity(depth == 0 ? 1 : 0.45)
                    .accessibilityHidden(depth > 0)
                    .allowsHitTesting(depth == 0)
                    .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
                    .task {
                        do {
                            try await Task.sleep(for: .seconds(voiceOver ? 7 : 3.5))
                            stack.removeAll { $0.id == entry.id }
                        } catch {}
                    }
            }
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 10)
        .frame(maxWidth: 440)
        .animation(reduceMotion ? nil : .snappy(duration: 0.28), value: stack.map(\.id))
        .onReceive(events) { notice in
            if stack.count >= 3 { stack.removeFirst() }
            stack.append(Entry(notice: notice))
            UIAccessibility.post(notification: .announcement, argument: "\(notice.title). \(notice.message)")
        }
    }

    private func toast(_ notice: ProfileNotice) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "checkmark.circle.fill")
                .font(.title)
                .foregroundStyle(.green)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(notice.title).font(.system(.headline, design: .rounded))
                Text(notice.message).font(.subheadline)
            }
            .accessibilityElement(children: .combine)
            Spacer(minLength: 0)
            Button { _ = stack.popLast() } label: {
                Image(systemName: "xmark")
                    .font(.footnote.bold())
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Fechar aviso")
        }
        .padding(.leading, 18)
        .padding(.trailing, 4)
        .padding(.vertical, 12)
        .background { surface }
        .shadow(color: .black.opacity(0.12), radius: 10, y: 5)
    }

    @ViewBuilder private var surface: some View {
        let shape = RoundedRectangle(cornerRadius: 32, style: .continuous)
        if reduceTransparency {
            shape.fill(Color(uiColor: .secondarySystemGroupedBackground))
        } else if #available(iOS 26.0, *) {
            Color.clear.glassEffect(.regular.tint(.green.opacity(0.15)), in: shape)
        } else {
            shape.fill(.regularMaterial).overlay(shape.fill(.green.opacity(0.1)))
        }
    }
}
