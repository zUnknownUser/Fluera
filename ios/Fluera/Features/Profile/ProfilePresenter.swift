import Foundation
import Combine

@MainActor
final class ProfilePresenter: ObservableObject, ProfilePresenting {
    let notices = PassthroughSubject<ProfileNotice, Never>()
    @Published var name = ""
    @Published private(set) var displayName = ""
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

    private func setProfile(name: String, exists: Bool) {
        displayName = name
        self.name = name
        hasProfile = exists
    }

    func present(_ response: ProfileResponse) {
        switch response {
        case .loading:
            busy = true
            error = nil
        case .loaded(let name, let hasProfile):
            setProfile(name: name, exists: hasProfile)
            loaded = true
        case .saved(let name):
            let notice: ProfileNotice = hasProfile ? .saved : .created
            setProfile(name: name, exists: true)
            notices.send(notice)
        case .deleted:
            setProfile(name: "", exists: false)
            notices.send(.deleted)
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
                error = "Não foi possível confirmar a remoção do perfil. A conta não foi excluída. Tente novamente."
            case .accountProvider:
                setProfile(name: "", exists: false)
                error = "Perfil removido, mas não foi possível revogar o acesso do provedor. A conta não foi excluída. Tente novamente."
            case .accountIdentity:
                setProfile(name: "", exists: false)
                error = "Perfil removido, mas não foi possível confirmar a exclusão da conta. Tente novamente."
            }
        case .finished:
            busy = false
        }
    }
}

