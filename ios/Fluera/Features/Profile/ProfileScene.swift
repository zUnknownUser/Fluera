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
