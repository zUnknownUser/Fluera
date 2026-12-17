import CryptoKit
import Foundation
import LearningCore

/// Só o melhor resultado de cada habilidade fica no aparelho, separado por conta.
public struct ConversationHistory: ConversationProgressStoring {
    private let key: String
    private let defaults: UserDefaults

    public init(uid: String, defaults: UserDefaults = .standard) {
        let digest = Data(SHA256.hash(data: Data(uid.utf8))).base64EncodedString()
        key = "fluera.missed-flight.v1." + digest
        self.defaults = defaults
    }

    public var levels: [ConversationSkill: PracticeLevel] {
        guard let data = defaults.data(forKey: key) else { return [:] }
        return (try? JSONDecoder().decode([ConversationSkill: PracticeLevel].self, from: data)) ?? [:]
    }

    public func save(_ skills: [ConversationSkill], level: PracticeLevel) {
        var updated = levels
        for skill in skills where (updated[skill]?.rawValue ?? -1) < level.rawValue {
            updated[skill] = level
        }
        guard let data = try? JSONEncoder().encode(updated) else { return }
        defaults.set(data, forKey: key)
    }

    public func clear() { defaults.removeObject(forKey: key) }
}
