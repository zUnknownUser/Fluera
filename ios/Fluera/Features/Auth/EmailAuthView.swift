import SwiftUI

struct EmailAuthView: View {
    @StateObject private var scene: EmailAuthScene
    init(authenticator: any EmailAuthenticating) {
        _scene = StateObject(wrappedValue: EmailAuthScene(authenticator: authenticator))
    }
    var body: some View {
        EmailAuthContent(model: scene.presenter, interactor: scene.interactor)
    }
}

private struct EmailAuthContent: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var model: EmailAuthPresenter
    let interactor: EmailAuthInteractor
    @FocusState private var focused: Field?
    private enum Field { case email, password, confirmation }

    private var headline: String {
        switch model.mode {
        case .signIn: "Que bom ter você aqui"
        case .create: "Comece sua jornada"
        case .reset: "Recupere sua senha"
        }
    }

    private var subtitle: String {
        switch model.mode {
        case .signIn: "Entre com seu e-mail para continuar."
        case .create: "Crie sua conta para come?ar a praticar."
        case .reset: "Informe seu e-mail e enviaremos um link para redefinir sua senha."
        }
    }

    private var actionTitle: String {
        switch model.mode {
        case .signIn: "Entrar"
        case .create: "Criar conta"
        case .reset: "Enviar link"
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    journeyBanner
                    VStack(alignment: .leading, spacing: 8) {
                        Text(model.resetSent ? "Confira seu e-mail" : headline)
                            .font(.system(.largeTitle, design: .rounded, weight: .bold))
                            .accessibilityAddTraits(.isHeader)
                        Text(model.resetSent ? "Se houver uma conta com esse e-mail, siga o link enviado para criar uma nova senha. Depois, volte para entrar." : subtitle)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if model.resetSent {
                        Button("Voltar para entrar") { interactor.changeMode(.signIn) }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.large)
                    } else {
                        fields
                        if let error = model.errorMessage {
                            Label(error, systemImage: "exclamationmark.circle")
                                .font(.subheadline)
                                .foregroundStyle(.red)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Button {
                            focused = nil
                            let request = model.request
                            Task { await interactor.submit(request) }
                        } label: {
                            HStack {
                                Spacer()
                                if model.busy { ProgressView().tint(.white) } else { Text(actionTitle) }
                                Spacer()
                            }
                            .frame(minHeight: 54)
                            .fontWeight(.semibold)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(Color(red: 0.0, green: 0.48, blue: 0.91))
                        .disabled(model.busy)
                        navigationLinks
                    }
                }
                .padding(24)
                .frame(maxWidth: 520, alignment: .leading)
                .frame(maxWidth: .infinity)
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Fechar") { dismiss() }.disabled(model.busy)
                }
            }
            .interactiveDismissDisabled(model.busy)
            .onChange(of: model.shouldDismiss) { if $0 { dismiss() } }
        }
    }

    private var journeyBanner: some View {
        ZStack(alignment: .bottomLeading) {
            GeometryReader { proxy in
                Image("LoginLondon")
                    .resizable()
                    .scaledToFill()
                    .frame(width: proxy.size.width, height: proxy.size.height)
                    .clipped()
            }
            LinearGradient(
                colors: [.clear, Color(red: 0.02, green: 0.14, blue: 0.28).opacity(0.88)],
                startPoint: .center, endPoint: .bottom
            )
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Image(systemName: "paperplane.fill")
                        .foregroundStyle(Color(red: 1, green: 0.55, blue: 0.12))
                    Text("FLUERA").tracking(1.6)
                }
                .font(.caption2.weight(.heavy))
                Text("Inglês para a vida real.")
                    .font(.headline.weight(.bold))
            }
            .foregroundStyle(.white)
            .padding(16)
        }
        .frame(height: 126)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .accessibilityHidden(true)
    }

    private var fields: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 8) {
                Text("E-mail").font(.subheadline.weight(.semibold))
                TextField("voce@exemplo.com", text: $model.email)
                    .textContentType(.emailAddress)
                    .keyboardType(.emailAddress)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(model.mode == .reset ? .done : .next)
                    .focused($focused, equals: .email)
                    .onSubmit { focused = model.mode == .reset ? nil : .password }
                    .authField()
            }
            if model.mode != .reset {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Senha").font(.subheadline.weight(.semibold))
                    SecureField("Sua senha", text: $model.password)
                        .textContentType(model.mode == .create ? .newPassword : .password)
                        .focused($focused, equals: .password)
                        .submitLabel(model.mode == .create ? .next : .done)
                        .onSubmit { focused = model.mode == .create ? .confirmation : nil }
                        .authField()
                    if model.mode == .create {
                        Text("Pelo menos 6 caracteres").font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            if model.mode == .create {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Confirmar senha").font(.subheadline.weight(.semibold))
                    SecureField("Repita sua senha", text: $model.confirmation)
                        .textContentType(.newPassword)
                        .focused($focused, equals: .confirmation)
                        .submitLabel(.done)
                        .onSubmit { focused = nil }
                        .authField()
                }
            }
        }
        .disabled(model.busy)
    }

    private var navigationLinks: some View {
        VStack(alignment: .leading, spacing: 18) {
            if model.mode == .signIn {
                Button("Esqueci minha senha") { interactor.changeMode(.reset) }
                HStack {
                    Text("Ainda não tem conta?").foregroundStyle(.secondary)
                    Button("Criar conta") { interactor.changeMode(.create) }.fontWeight(.semibold)
                }
            } else {
                Button("Já tem conta? Entrar") { interactor.changeMode(.signIn) }
            }
        }
        .font(.subheadline)
        .disabled(model.busy)
    }
}

private extension View {
    func authField() -> some View {
        self.padding(14)
            .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.blue.opacity(0.18)))
    }
}
