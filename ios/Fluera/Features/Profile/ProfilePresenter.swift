import Foundation
import Combine

@MainActor
final class ProfilePresenter: ObservableObject, ProfilePresenting {
    @Published var name = ""
    @Published private(set) var loaded = false
    @Published private(set) var hasProfile = false
    @Published private(set) var busy = false
    @Published private(set) var error: String?
    private let accountDeletionAvailable: Bool

    init(accountDeletionAvailable: Bool) {
        self.accountDeletionAvailable = accountDeletionAvailable
    }
    var canDeleteAccount: Bool { !busy && accountDeletionAvailable }
    var canSave: Bool { !busy && ProfileName.isValid(name) }

    func present(_ response: ProfileResponse) {
        switch response {
        case .loading:
            busy = true
            error = nil
        case .loaded(let name, let hasProfile):
            self.name = name
            self.hasProfile = hasProfile
            loaded = true
        case .saved(let name):
            self.name = name
            hasProfile = true
        case .deleted:
            hasProfile = false
            name = ""
        case .failed(let failure):
            switch failure {
            case .load:
                loaded = false
                error = "Não foi possível carregar o perfil. Tente novamente."
            case .save:
                error = "Não foi possível salvar o perfil. Tente novamente."
            case .delete:
                error = "Não foi possível excluir o perfil. Tente novamente."
            case .account:
                error = "Não foi possível iniciar a exclusão da conta. Tente novamente."
            case .accountProfile:
                loaded = false
                error = "Não foi possível confirmar a remo?ão do perfil. A conta não foi excluída. Tente novamente."
            case .accountProvider:
                hasProfile = false
                name = ""
                error = "Perfil removido, mas não foi possível revogar o acesso do provedor. A conta não foi excluída. Tente novamente."
            case .accountIdentity:
                hasProfile = false
                name = ""
                error = "Perfil removido, mas não foi possível confirmar a exclusão da conta. Tente novamente."
            }
        case .finished:
            busy = false
        }
    }
}

