import Foundation
import LearningCore
import LearningData

struct AppServices: Sendable {
    let system: (any SystemProbing)?
    let conversation: HTTPConversationClient?
    let account: HTTPAccountClient?

    init(origin: String?) throws {
        guard let origin, !origin.isEmpty else {
            system = nil
            conversation = nil
            account = nil
            return
        }
        guard let url = URL(string: origin, encodingInvalidCharacters: false) else {
            throw SyncError.insecureEndpoint
        }
        system = try HTTPSystemProbe(baseURL: url)
        conversation = try HTTPConversationClient(baseURL: url)
        account = try HTTPAccountClient(baseURL: url)
    }

    static func configured(in bundle: Bundle) throws -> Self {
        try Self(origin: bundle.object(forInfoDictionaryKey: "FlueraAPIBaseURL") as? String)
    }
}
