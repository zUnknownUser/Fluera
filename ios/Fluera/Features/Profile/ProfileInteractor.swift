import Foundation
import Combine

@MainActor
final class ProfileInteractor {
    private let service: (any ProfileServicing)?
    private let accountDeletion: (any AccountDeleting)?
    private let presenter: any ProfilePresenting
    private var busy = false
    private var hasProfile = false
    private enum Failure: Error { case unavailable }

    init(service: (any ProfileServicing)?, accountDeletion: (any AccountDeleting)?, presenter: any ProfilePresenting) {
        self.service = service
        self.accountDeletion = accountDeletion
        self.presenter = presenter
    }

    private func begin() -> Bool {
        guard !busy else { return false }
        busy = true
        presenter.present(.loading)
        return true
    }
    private func finish() {
        busy = false
        presenter.present(.finished)
    }

    func load() async {
        guard begin() else { return }
        defer { finish() }
        do {
            guard let service else { throw Failure.unavailable }
            let result = try await service.read()
            hasProfile = result != nil
            presenter.present(.loaded(name: result ?? service.suggestedName, hasProfile: hasProfile))
        } catch is CancellationError {
        } catch {
            presenter.present(.failed(.load))
        }
    }

    func save(name: String) async {
        guard ProfileName.isValid(name), begin() else { return }
        defer { finish() }
        do {
            guard let service else { throw Failure.unavailable }
            let saved: String
            if hasProfile { saved = try await service.update(name: name) }
            else { saved = try await service.create(name: name) }
            hasProfile = true
            presenter.present(.saved(name: saved))
        } catch is CancellationError {
        } catch {
            presenter.present(.failed(.save))
        }
    }

    func delete() async {
        guard hasProfile, begin() else { return }
        defer { finish() }
        do {
            guard let service else { throw Failure.unavailable }
            try await service.delete()
            hasProfile = false
            presenter.present(.deleted)
        } catch is CancellationError {
        } catch {
            presenter.present(.failed(.delete))
        }
    }
}

extension ProfileInteractor {
    func deleteAccount() async {
        guard begin() else { return }
        defer { finish() }
        do {
            guard let accountDeletion else { throw Failure.unavailable }
            try await accountDeletion.deleteAccount()
        } catch is CancellationError {
        } catch AccountDeletionFailure.profile {
            presenter.present(.failed(.accountProfile))
        } catch AccountDeletionFailure.provider {
            hasProfile = false
            presenter.present(.failed(.accountProvider))
        } catch AccountDeletionFailure.identity {
            hasProfile = false
            presenter.present(.failed(.accountIdentity))
        } catch {
            presenter.present(.failed(.account))
        }
    }
}

