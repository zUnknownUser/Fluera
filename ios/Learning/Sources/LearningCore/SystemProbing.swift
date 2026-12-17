public enum SystemCheck: CaseIterable, Sendable {
    case health
    case readiness
    case information
}

public struct SystemReport: Sendable, Equatable {
    public enum Result: Sendable, Equatable {
        case healthy
        case ready
        case notReady
        case information(apiVersion: String)
    }

    public let requestID: String
    public let result: Result

    public init(requestID: String, result: Result) {
        self.requestID = requestID
        self.result = result
    }
}

/// Porta técnica. As implementações cuidam do transporte e da validação do contrato.
public protocol SystemProbing: Sendable {
    func check(_ check: SystemCheck) async throws -> SystemReport
}
