import SwiftUI

struct ProfileView: View {
    @ObservedObject var model: ProfilePresenter
    let interactor: ProfileInteractor
    let onSignOut: () -> Void
    @State private var panel: ProfilePanel?
    @State private var confirmedDeletion: DeletionTarget?
    @State private var icon = FlueraIcon(alternateName: UIApplication.shared.alternateIconName)
    @FocusState private var nameFocused: Bool
    @Environment(\.dynamicTypeSize) private var typeSize

    private let blue = Color(red: 0.02, green: 0.25, blue: 0.65)

    private var initial: String? {
        (model.hasProfile ? model.displayName : model.name).trimmingCharacters(in: .whitespacesAndNewlines).first.map { String($0).uppercased() }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                hero
                if model.loaded {
                    profileCard
                } else if model.busy {
                    ProgressView("Carregando perfil...")
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(20)
                } else {
                    Button("Tentar novamente") { Task { await interactor.load() } }
                        .font(.headline)
                        .padding(20)
                }
                if let error = model.error {
                    Label(error, systemImage: "exclamationmark.circle")
                        .font(.subheadline)
                        .foregroundStyle(.red)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                AppearanceSettings(panel: $panel, icon: icon)
                accountCard
            }
            .frame(maxWidth: 620)
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .padding(.bottom, 36)
            .frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Color(uiColor: .systemGroupedBackground))
        .navigationTitle("Perfil")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $panel, onDismiss: finishPanel) { presented in
            ProfileSheet(panel: presented, icon: icon) { confirmedDeletion = $0 }
        }
        .onChange(of: panel) { _, _ in nameFocused = false }
    }

    private func finishPanel() {
        let selected = FlueraIcon(alternateName: UIApplication.shared.alternateIconName)
        if selected != icon {
            icon = selected
            model.notices.send(.iconChanged)
        }

        // A reautenticação só pode ser apresentada depois que a folha fechar.
        guard let target = confirmedDeletion else { return }
        confirmedDeletion = nil
        Task {
            switch target {
            case .account: await interactor.deleteAccount()
            case .profile: await interactor.delete()
            }
        }
    }

    private var hero: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 10) {
                ZStack {
                    Circle().fill(.white)
                    if let initial, model.loaded {
                        Text(initial).font(.system(size: 20, weight: .bold, design: .rounded))
                    } else {
                        Image(systemName: "person.fill").font(.system(size: 18, weight: .semibold))
                    }
                }
                .foregroundStyle(blue)
                .frame(width: 44, height: 44)
                .accessibilityHidden(true)
                Text(model.hasProfile && !model.displayName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? model.displayName : "Seu espaço no Fluera")
                    .font(.headline.bold())
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            Text(model.loaded ? (model.hasProfile ? "Seu perfil está criado. Você pode atualizar seu nome quando quiser." : "Crie seu perfil para deixar o Fluera com a sua cara.") : "Um espaço para você.")
                .font(.subheadline)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(20)
        .padding(.trailing, typeSize.isAccessibilitySize ? 0 : 96)
        .frame(maxWidth: .infinity, minHeight: 142, alignment: .leading)
        .foregroundStyle(.white)
        .background {
            GeometryReader { geometry in
                ZStack {
                    blue
                    if !typeSize.isAccessibilitySize {
                        Image(.homeSky)
                            .resizable()
                            .scaledToFill()
                            .frame(width: geometry.size.width, height: geometry.size.height)
                            .clipped()
                        LinearGradient(stops: [
                            .init(color: blue, location: 0),
                            .init(color: blue.opacity(0.96), location: 0.55),
                            .init(color: blue.opacity(0.75), location: 0.72),
                            .init(color: .clear, location: 1)
                        ], startPoint: .leading, endPoint: .trailing)
                    }
                }
                .accessibilityHidden(true)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 24))
    }


    private var profileCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text(model.hasProfile ? "Seus dados" : "Vamos começar")
                    .font(.title3.bold())
                Text("Escolha como quer aparecer no Fluera.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            VStack(alignment: .leading, spacing: 8) {
                Text("Nome").font(.subheadline.weight(.semibold)).accessibilityHidden(true)
                TextField("Nome", text: $model.name)
                    .textContentType(.name)
                    .textInputAutocapitalization(.words)
                    .submitLabel(.done)
                    .focused($nameFocused)
                    .onSubmit { nameFocused = false }
                    .disabled(model.busy)
                    .padding(14)
                    .background(Color(uiColor: .systemBackground), in: RoundedRectangle(cornerRadius: 14))
                Text(ProfileName.isValid(model.name) ? "Até 100 caracteres." : "Nome inválido. Tente outro com até 100 caracteres.")
                    .font(.caption)
                    .foregroundStyle(ProfileName.isValid(model.name) ? Color.secondary : Color.red)
            }
            Button {
                nameFocused = false
                Task { await interactor.save(name: model.name) }
            } label: {
                HStack(spacing: 8) {
                    if model.busy { ProgressView().tint(.white) }
                    Text(model.busy ? "Aguarde..." : (model.hasProfile ? "Salvar alterações" : "Criar perfil"))
                        .font(.headline)
                }
                .frame(maxWidth: .infinity, minHeight: 52)
                .padding(.horizontal, 12)
                .foregroundStyle(.white)
                .background(blue.opacity(model.canSave ? 1 : 0.5), in: RoundedRectangle(cornerRadius: 14))
            }
            .disabled(!model.canSave)
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            RoundedRectangle(cornerRadius: 24)
                .fill(Color(uiColor: .secondarySystemGroupedBackground))
                .overlay {
                    RoundedRectangle(cornerRadius: 24).fill(blue.opacity(0.08))
                }
        }
    }

    private var accountCard: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Conta")
                .font(.title3.bold())
            Text("Gerencie seu acesso e seu perfil.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .padding(.bottom, 8)
            Button(action: onSignOut) {
                actionLabel("Sair", icon: "rectangle.portrait.and.arrow.right")
            }
            .foregroundStyle(Color(uiColor: .link))
            .disabled(model.busy)
            if model.hasProfile {
                Divider()
                Button(role: .destructive) { panel = .deleteProfile } label: {
                    actionLabel("Excluir perfil", icon: "person.crop.circle.badge.minus")
                }
                .foregroundStyle(.red)
                .disabled(model.busy)
            }
            Divider()
            Button(role: .destructive) { panel = .deleteAccount } label: {
                actionLabel("Excluir conta", icon: "trash")
            }
            .foregroundStyle(.red)
            .disabled(!model.canDeleteAccount)
        }
        .buttonStyle(.plain)
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 24))
    }

    private func actionLabel(_ title: String, icon: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 18))
                .frame(width: 24)
                .accessibilityHidden(true)
            Text(title).font(.body.weight(.medium))
            Spacer(minLength: 8)
            Image(systemName: "chevron.right")
                .font(.system(size: 12, weight: .semibold))
                .accessibilityHidden(true)
        }
        .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
        .contentShape(Rectangle())
    }
}
