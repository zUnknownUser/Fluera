import Foundation

enum EmailAuthMode { case signIn, create, reset }
struct EmailAuthRequest {
    let mode: EmailAuthMode
    let email: String
    let password: String
    let confirmation: String
}
enum EmailAuthValidation { case email, password, weakPassword, confirmation }
enum EmailAuthResponse {
    case modeChanged(EmailAuthMode), loading, invalid(EmailAuthValidation)
    case authenticated, resetSent, failure(EmailAuthMode), cancelled
}

@MainActor
protocol EmailAuthPresenting: AnyObject {
    func present(_ response: EmailAuthResponse)
}

@MainActor
protocol EmailAuthenticating: AnyObject {
    func signIn(email: String, password: String) async throws
    func createAccount(email: String, password: String) async throws
    func sendPasswordReset(email: String) async throws
}
extension AuthSession: EmailAuthenticating {}

@MainActor
final class EmailAuthInteractor {
    private let authenticator: any EmailAuthenticating
    private let presenter: any EmailAuthPresenting
    private var busy = false

    init(authenticator: any EmailAuthenticating, presenter: any EmailAuthPresenting) {
        self.authenticator = authenticator
        self.presenter = presenter
    }

    func changeMode(_ mode: EmailAuthMode) {
        guard !busy else { return }
        presenter.present(.modeChanged(mode))
    }

    func submit(_ request: EmailAuthRequest) async {
        guard !busy else { return }
        let address = request.email.trimmingCharacters(in: .whitespacesAndNewlines)
        guard address.contains("@"), !address.hasPrefix("@"), !address.hasSuffix("@") else {
            presenter.present(.invalid(.email)); return
        }
        if request.mode != .reset && request.password.isEmpty {
            presenter.present(.invalid(.password)); return
        }
        if request.mode == .create && request.password.count < 6 {
            presenter.present(.invalid(.weakPassword)); return
        }
        if request.mode == .create && request.password != request.confirmation {
            presenter.present(.invalid(.confirmation)); return
        }
        busy = true
        presenter.present(.loading)
        defer { busy = false }
        do {
            switch request.mode {
            case .signIn:
                try await authenticator.signIn(email: address, password: request.password)
                presenter.present(.authenticated)
            case .create:
                try await authenticator.createAccount(email: address, password: request.password)
                presenter.present(.authenticated)
            case .reset:
                try await authenticator.sendPasswordReset(email: address)
                presenter.present(.resetSent)
            }
        } catch is CancellationError {
            presenter.present(.cancelled)
        } catch {
            presenter.present(.failure(request.mode))
        }
    }
}
