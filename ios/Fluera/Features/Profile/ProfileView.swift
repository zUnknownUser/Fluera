import SwiftUI

struct ProfileView: View {
    @ObservedObject var model: ProfilePresenter
    let interactor: ProfileInteractor
    let onSignOut: () -> Void
    @EnvironmentObject private var session: AuthSession
    @State private var showPasswordChange = false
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
                AccountAccessCard(account: session.account) { showPasswordChange = true }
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
        .sheet(isPresented: $showPasswordChange) { PasswordChangeView(security: session) }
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

private struct AccountAccessCard: View {
    let account: AccountIdentity?
    let onChangePassword: () -> Void
    private let blue = Color(red: 0.02, green: 0.25, blue: 0.65)

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Seus dados de acesso").font(.title3.bold())
                Text("Informações usadas para entrar no Fluera.")
                    .font(.subheadline).foregroundStyle(.secondary)
            }
            if let account {
                detail("E-mail", value: account.email ?? "Não informado pelo provedor", icon: "envelope")
                if account.email != nil {
                    Text(account.emailVerified ? "E-mail verificado" : "E-mail ainda não verificado")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Divider()
                detail("Forma de acesso", value: account.providerDescription, icon: "person.badge.key")
                Divider()
                if account.hasPassword && account.email != nil {
                    Button(action: onChangePassword) {
                        HStack(spacing: 12) {
                            Image(systemName: "lock.fill").foregroundStyle(blue).frame(width: 30)
                            VStack(alignment: .leading, spacing: 3) {
                                Text("Senha").font(.subheadline.weight(.semibold))
                                Text("Trocar senha").font(.subheadline).foregroundStyle(blue)
                            }
                            Spacer(minLength: 8)
                            Image(systemName: "chevron.right").font(.caption.bold()).foregroundStyle(blue)
                        }
                        .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint("Abre a alteração de senha")
                } else {
                    detail("Senha", value: account.hasPassword ? "Indisponível no momento" : "Gerenciada pelo provedor de acesso", icon: "lock")
                }
            } else {
                Text("Dados de acesso indisponíveis no momento.").font(.subheadline).foregroundStyle(.secondary)
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 24))
    }

    private func detail(_ title: String, value: String, icon: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon).foregroundStyle(blue).frame(width: 30)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.subheadline.weight(.semibold))
                Text(value).font(.subheadline).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
    }
}

private struct PasswordChangeView: View {
    @StateObject private var scene: PasswordChangeScene
    init(security: any AccountSecurityClient) {
        _scene = StateObject(wrappedValue: PasswordChangeScene(security: security))
    }
    var body: some View {
        PasswordChangeForm(model: scene.presenter, interactor: scene.interactor)
    }
}

private struct PasswordChangeForm: View {
    @ObservedObject var model: PasswordChangePresenter
    let interactor: PasswordChangeInteractor
    @Environment(\.dismiss) private var dismiss
    private let blue = Color(red: 0.02, green: 0.25, blue: 0.65)

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    if model.succeeded {
                        Label("Senha alterada", systemImage: "checkmark.circle.fill")
                            .font(.title3.bold()).foregroundStyle(blue)
                        Text("Sua senha de acesso foi atualizada.").font(.subheadline)
                        Button("Concluir") { dismiss() }.font(.headline)
                    } else {
                        VStack(alignment: .leading, spacing: 5) {
                            Text("Proteja seu acesso").font(.title2.bold())
                            Text("Confirme sua senha atual e escolha uma nova.")
                                .font(.subheadline).foregroundStyle(.secondary)
                        }
                        field("Senha atual", text: $model.current, contentType: .password)
                        field("Nova senha", text: $model.new, contentType: .newPassword)
                        field("Confirmar nova senha", text: $model.confirmation, contentType: .newPassword)
                        Text("Use pelo menos 6 caracteres.").font(.caption).foregroundStyle(.secondary)
                        if let error = model.errorMessage {
                            Label(error, systemImage: "exclamationmark.circle").font(.subheadline).foregroundStyle(.red)
                        }
                        Button {
                            Task { await interactor.submit(model.request) }
                        } label: {
                            HStack(spacing: 8) {
                                if model.busy { ProgressView().tint(.white) }
                                Text(model.busy ? "Aguarde..." : "Salvar nova senha").font(.headline)
                            }
                            .frame(maxWidth: .infinity, minHeight: 52)
                            .foregroundStyle(.white)
                            .background(blue.opacity(model.busy ? 0.6 : 1), in: RoundedRectangle(cornerRadius: 14))
                        }
                        .disabled(model.busy)
                    }
                }
                .padding(20)
                .frame(maxWidth: 620, alignment: .leading)
                .frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle("Trocar senha")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(model.succeeded ? "Fechar" : "Cancelar") { dismiss() }.disabled(model.busy)
                }
            }
        }
        .interactiveDismissDisabled(model.busy)
        .onDisappear { model.clearSecrets() }
        .onChange(of: model.current) { _, _ in model.errorMessage = nil }
        .onChange(of: model.new) { _, _ in model.errorMessage = nil }
        .onChange(of: model.confirmation) { _, _ in model.errorMessage = nil }
    }

    private func field(_ title: String, text: Binding<String>, contentType: UITextContentType) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.subheadline.weight(.semibold)).accessibilityHidden(true)
            SecureField(title, text: text)
                .textContentType(contentType)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .disabled(model.busy)
                .padding(14)
                .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14))
        }
    }
}
