import Combine

@MainActor
final class EmailAuthPresenter: ObservableObject, EmailAuthPresenting {
    @Published var email = ""
    @Published var password = ""
    @Published var confirmation = ""
    @Published private(set) var mode: EmailAuthMode = .signIn
    @Published private(set) var busy = false
    @Published private(set) var errorMessage: String?
    @Published private(set) var resetSent = false
    @Published private(set) var shouldDismiss = false

    var request: EmailAuthRequest {
        EmailAuthRequest(mode: mode, email: email, password: password, confirmation: confirmation)
    }

    func present(_ response: EmailAuthResponse) {
        switch response {
        case .modeChanged(let next):
            mode = next
            password = ""
            confirmation = ""
            errorMessage = nil
            resetSent = false
        case .loading:
            busy = true
            errorMessage = nil
        case .invalid(let reason):
            switch reason {
            case .email: errorMessage = "Informe um e-mail válido."
            case .password: errorMessage = "Informe sua senha."
            case .weakPassword: errorMessage = "Use pelo menos 6 caracteres na senha."
            case .confirmation: errorMessage = "As senhas não coincidem."
            }
        case .authenticated:
            busy = false
            password = ""
            confirmation = ""
            shouldDismiss = true
        case .resetSent:
            busy = false
            resetSent = true
        case .failure(let mode):
            busy = false
            errorMessage = mode == .reset ? "Não foi possível solicitar o link. Tente novamente." : "Não foi possível continuar. Confira seus dados e tente novamente."
        case .cancelled:
            busy = false
        }
    }
}


@MainActor
final class EmailAuthScene: ObservableObject {
    let presenter: EmailAuthPresenter
    let interactor: EmailAuthInteractor
    init(authenticator: any EmailAuthenticating) {
        let presenter = EmailAuthPresenter()
        self.presenter = presenter
        self.interactor = EmailAuthInteractor(authenticator: authenticator, presenter: presenter)
    }
}
