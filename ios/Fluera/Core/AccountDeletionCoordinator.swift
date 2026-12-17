import Foundation

@MainActor
protocol AccountIdentityDeleting {
    func reauthenticate() async throws
    func revokeProviderAccess() async throws
    func deleteIdentity() async throws
}

@MainActor
protocol AccountDeleting {
    func deleteAccount() async throws
}

enum AccountDeletionFailure: Error {
    case profile, provider, identity
}

@MainActor
final class AccountDeletionCoordinator: AccountDeleting {
    private let profile: any ProfileServicing
    private let identity: any AccountIdentityDeleting

    init(profile: any ProfileServicing, identity: any AccountIdentityDeleting) {
        self.profile = profile
        self.identity = identity
    }

    func deleteAccount() async throws {
        try await identity.reauthenticate()
        do { try await profile.delete() }
        catch { throw AccountDeletionFailure.profile }
        do { try await identity.revokeProviderAccess() }
        catch { throw AccountDeletionFailure.provider }
        do { try await identity.deleteIdentity() }
        catch { throw AccountDeletionFailure.identity }
    }
}
