import Foundation
import Combine

@MainActor
protocol ProfileServicing {
    var suggestedName: String { get }
    func read() async throws -> String?
    func create(name: String) async throws -> String
    func update(name: String) async throws -> String
    func delete() async throws
}

enum ProfileName {
    static func isValid(_ name: String) -> Bool {
        name.unicodeScalars.count <= 100 && !name.contains("\0")
    }
}

enum ProfileFailure {
    case load, save, delete, account, accountProfile, accountProvider, accountIdentity
}

enum ProfileResponse {
    case loading
    case loaded(name: String, hasProfile: Bool)
    case saved(name: String)
    case deleted
    case failed(ProfileFailure)
    case finished
}

@MainActor
protocol ProfilePresenting: AnyObject {
    func present(_ response: ProfileResponse)
}

