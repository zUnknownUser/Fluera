import SwiftUI

enum DeletionTarget {
    case profile, account

    var title: String { self == .account ? "Excluir conta?" : "Excluir perfil?" }
    var action: String { self == .account ? "Excluir conta" : "Excluir perfil" }

    var details: String {
        switch self {
        case .profile: "Seu perfil será removido do Fluera. A conta de login continuará ativa."
        case .account: "Sua conta de login e seu perfil serão excluídos. Você precisará confirmar sua identidade. Essa ação não pode ser desfeita."
        }
    }
}

struct DeletionConfirmation: View {
    let target: DeletionTarget
    let confirm: () -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.accessibilitySwitchControlEnabled) private var switchControl
    @State private var pressing = false
    @State private var submitted = false
    @State private var accessibleConfirmation = false
    private let duration = 1.5

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 32))
                .foregroundStyle(.red)
                .frame(width: 82, height: 82)
                .background(.red.opacity(0.11), in: Circle())
                .overlay(Circle().strokeBorder(.red.opacity(0.17)))
                .scaleEffect(pressing && !reduceMotion ? 1.08 : 1)
                .animation(.easeOut(duration: 0.17), value: pressing)
                .accessibilityHidden(true)
            Text(target.title)
                .font(.system(.title, design: .rounded, weight: .bold))
                .accessibilityAddTraits(.isHeader)
            Text(target.details)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            if voiceOver || switchControl {
                Button(target.action, role: .destructive) { accessibleConfirmation = true }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
            } else {
                hold
            }
            Button("Cancelar", role: .cancel) { dismiss() }
                .frame(minHeight: 44)
        }
        .multilineTextAlignment(.center)
        .disabled(submitted)
        .onChange(of: phase) { _, next in
            if next != .active { dismiss() }
        }
        .alert(target.title, isPresented: $accessibleConfirmation) {
            Button("Cancelar", role: .cancel) {}
            Button(target.action, role: .destructive, action: submit)
        } message: {
            Text(target.details)
        }
    }

    private var hold: some View {
        Label(pressing ? "Continue segurando…" : "Segure para excluir", systemImage: "trash.fill")
            .font(.headline)
            .foregroundStyle(.white)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 56)
            .background {
                GeometryReader { proxy in
                    Color(red: 0.79, green: 0.11, blue: 0.16)
                        .overlay(alignment: .leading) {
                            Color.black.opacity(0.26)
                                .frame(width: pressing ? proxy.size.width : 0)
                                .animation(pressing ? .linear(duration: duration) : .easeOut(duration: 0.1), value: pressing)
                        }
                }
            }
            .clipShape(Capsule())
            .contentShape(Capsule())
            .onLongPressGesture(minimumDuration: duration, maximumDistance: 24, perform: submit) { active in
                pressing = active
            }
            .sensoryFeedback(.impact(weight: .light), trigger: pressing) { _, new in new }
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { accessibleConfirmation = true }
    }

    private func submit() {
        guard phase == .active, !submitted else { return }
        submitted = true
        confirm()
        dismiss()
    }
}
