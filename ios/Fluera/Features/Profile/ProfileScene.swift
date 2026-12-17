import Foundation
import Combine

@MainActor
final class ProfileScene: ObservableObject {
    let presenter: ProfilePresenter
    let interactor: ProfileInteractor

    init(service: (any ProfileServicing)?, accountDeletion: (any AccountDeleting)? = nil) {
        let presenter = ProfilePresenter(accountDeletionAvailable: accountDeletion != nil)
        self.presenter = presenter
        self.interactor = ProfileInteractor(service: service, accountDeletion: accountDeletion, presenter: presenter)
    }
}

struct PasswordChangeRequest {
    let current: String
    let new: String
    let confirmation: String
    var validationMessage: String? {
        if current.isEmpty { return "Informe a senha atual." }
        if new.count < 6 { return "Use pelo menos 6 caracteres na nova senha." }
        if new != confirmation { return "As senhas não coincidem." }
        if new == current { return "Escolha uma senha diferente da atual." }
        return nil
    }
}

@MainActor
final class PasswordChangePresenter: ObservableObject {
    @Published var current = ""
    @Published var new = ""
    @Published var confirmation = ""
    @Published var busy = false
    @Published var succeeded = false
    @Published var errorMessage: String?
    var request: PasswordChangeRequest { .init(current: current, new: new, confirmation: confirmation) }
    func clearSecrets() { current = ""; new = ""; confirmation = "" }
}

@MainActor
final class PasswordChangeInteractor {
    private let security: any AccountSecurityClient
    private let presenter: PasswordChangePresenter
    init(security: any AccountSecurityClient, presenter: PasswordChangePresenter) {
        self.security = security
        self.presenter = presenter
    }
    func submit(_ request: PasswordChangeRequest) async {
        guard !presenter.busy else { return }
        if let message = request.validationMessage { presenter.errorMessage = message; return }
        guard security.account?.hasPassword == true else {
            presenter.errorMessage = "A troca de senha não está disponível para este acesso."
            return
        }
        presenter.errorMessage = nil
        presenter.busy = true
        defer { presenter.busy = false }
        do {
            try await security.changePassword(current: request.current, new: request.new)
            presenter.clearSecrets()
            presenter.succeeded = true
        } catch {
            switch error as? AccountSecurityError {
            case .invalidCredentials: presenter.errorMessage = "Não foi possível confirmar a senha atual."
            case .weakPassword: presenter.errorMessage = "A nova senha não atende aos requisitos. Tente outra."
            case .network: presenter.errorMessage = "Verifique sua conexão e tente novamente."
            case .rateLimited: presenter.errorMessage = "Muitas tentativas. Aguarde e tente novamente."
            case .unavailable: presenter.errorMessage = "A troca de senha não está disponível para este acesso."
            default: presenter.errorMessage = "Não foi possível alterar a senha. Tente novamente."
            }
        }
    }
}

@MainActor
final class PasswordChangeScene: ObservableObject {
    let presenter: PasswordChangePresenter
    let interactor: PasswordChangeInteractor
    init(security: any AccountSecurityClient) {
        let presenter = PasswordChangePresenter()
        self.presenter = presenter
        self.interactor = PasswordChangeInteractor(security: security, presenter: presenter)
    }
}
