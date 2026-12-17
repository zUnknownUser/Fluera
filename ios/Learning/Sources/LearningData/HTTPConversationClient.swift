import Foundation
import LearningCore

public struct HTTPConversationClient: Sendable {
    private let client: APIClient

    public init(baseURL: URL) throws {
        try self.init(client: APIClient(baseURL: baseURL))
    }

    init(client: APIClient) throws {
        try client.validateOrigin()
        self.client = client
    }

    private func validate(_ token: String) throws {
        guard !token.isEmpty, token.utf8.allSatisfy({ (33...126).contains($0) })
        else { throw SyncError.unauthorized }
    }

    public func turn(_ request: ConversationRequest, token: String) async throws -> ConversationReply {
        try validate(token)
        let body = try JSON.encode(request)
        guard body.count <= 16 * 1024 else { throw ConversationError.tooLarge }
        // A espera pelo provedor ocupa até 7 s no servidor. Mantemos a margem de rede
        // dentro dos 15 s por recurso e o POST sem retentativas automáticas.
        let result = try await client.request(
            "v1/conversation/turn", token: token, body: body, timeoutInterval: 12
        )
        guard result.status == 200,
              let reply = try? JSON.decode(ConversationReply.self, result.data),
              reply.isValid(for: request)
        else { throw SyncError.invalidResponse }
        return reply
    }

    public func voice(text: String, token: String) async throws -> Data {
        try validate(token)
        guard text.isValidSpeech(maxLength: 300) else { throw ConversationError.invalidTurn }
        let result = try await client.request(
            "v1/conversation/voice", token: token, body: JSON.encode(["text": text]),
            timeoutInterval: 10, accept: .wave
        )
        let type = result.contentType?.components(separatedBy: ";").first?.trimmingCharacters(in: .whitespaces)
        guard result.status == 200, type?.lowercased() == ResponseFormat.wave.rawValue,
              Self.isVoiceWave(result.data) else { throw SyncError.invalidResponse }
        return result.data
    }

    /// O servidor normaliza a saída em WAV canônico com cabeçalho de 44 bytes.
    private static func isVoiceWave(_ data: Data) -> Bool {
        guard data.count > 44, data.count <= ResponseFormat.wave.maximumBytes,
              data.count.isMultiple(of: 2) else { return false }
        return data.withUnsafeBytes { bytes in
            func word(_ offset: Int) -> UInt16 {
                UInt16(littleEndian: bytes.loadUnaligned(fromByteOffset: offset, as: UInt16.self))
            }
            func size(_ offset: Int) -> UInt32 {
                UInt32(littleEndian: bytes.loadUnaligned(fromByteOffset: offset, as: UInt32.self))
            }
            return bytes.starts(with: "RIFF".utf8) && size(4) == data.count - 8
                && bytes[8..<16].elementsEqual("WAVEfmt ".utf8) && size(16) == 16
                && word(20) == 1 && word(22) == 1 && size(24) == 24_000 && size(28) == 48_000
                && word(32) == 2 && word(34) == 16
                && bytes[36..<40].elementsEqual("data".utf8) && size(40) == data.count - 44
        }
    }
}
