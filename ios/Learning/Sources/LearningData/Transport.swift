import Foundation
import OSLog
import os

enum Telemetry {
    static let signposter = OSSignposter(subsystem: "br.com.fluera.app", category: "LearningData")
}

public enum SyncError: Error, Equatable, Sendable {
    case unauthorized
    case unavailable
    case invalidResponse
    case staleResponse
    case insecureEndpoint
    case status(Int)
    case keychain(Int32)
    case identityChanged
}

struct HTTPReply: Sendable {
    let status: Int
    let data: Data
    let etag: String?
    let retryAfter: String?
    let requestID: String?
    let contentType: String?

    init(
        status: Int, data: Data = Data(), etag: String? = nil,
        retryAfter: String? = nil, requestID: String? = nil, contentType: String? = nil
    ) {
        self.status = status
        self.data = data
        self.etag = etag
        self.retryAfter = retryAfter
        self.requestID = requestID
        self.contentType = contentType
    }
}

protocol Transport: Sendable {
    func send(_ request: URLRequest) async throws -> HTTPReply
}

enum ResponseFormat: String {
    case json = "application/json"
    case wave = "audio/wav"

    var maximumBytes: Int { self == .wave ? 1_572_864 : 512 * 1024 }
}

/// Aplica o limite antes de enfileirar blocos, inclusive sem Content-Length.
private final class BoundedResponse: NSObject, URLSessionDataDelegate {
    let chunks: AsyncThrowingStream<Data, Error>.Continuation
    private let remaining: OSAllocatedUnfairLock<Int>

    init(limit: Int, chunks: AsyncThrowingStream<Data, Error>.Continuation) {
        self.chunks = chunks
        remaining = OSAllocatedUnfairLock(initialState: limit)
    }

    func urlSession(
        _ session: URLSession, dataTask: URLSessionDataTask, didReceive response: URLResponse,
        completionHandler: @escaping @Sendable (URLSession.ResponseDisposition) -> Void
    ) {
        guard response is HTTPURLResponse, response.expectedContentLength <= remaining.withLock({ $0 })
        else {
            chunks.finish(throwing: SyncError.invalidResponse)
            completionHandler(.cancel)
            return
        }
        completionHandler(.allow)
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        let fits = remaining.withLock { bytes in
            guard data.count <= bytes else { return false }
            bytes -= data.count
            return true
        }
        guard fits else {
            chunks.finish(throwing: SyncError.invalidResponse)
            dataTask.cancel()
            return
        }
        chunks.yield(data)
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        chunks.finish(throwing: error)
    }

    func urlSession(
        _ session: URLSession, task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest, completionHandler: @escaping @Sendable (URLRequest?) -> Void
    ) {
        chunks.finish(throwing: SyncError.status(response.statusCode))
        completionHandler(nil)
    }
}

struct SessionTransport: Transport {
    private let session: URLSession

    init(configuration: URLSessionConfiguration = .ephemeral) {
        configuration.urlCache = nil
        configuration.httpCookieStorage = nil
        configuration.urlCredentialStorage = nil
        configuration.timeoutIntervalForRequest = 8
        configuration.timeoutIntervalForResource = 15
        configuration.waitsForConnectivity = false
        session = URLSession(configuration: configuration)
    }

    func send(_ request: URLRequest) async throws -> HTTPReply {
        let log = Telemetry.signposter
        let interval = log.beginInterval("HTTP", id: log.makeSignpostID())
        defer { log.endInterval("HTTP", interval) }
        let format = ResponseFormat(rawValue: request.value(forHTTPHeaderField: "Accept") ?? "") ?? .json
        let (chunks, continuation) = AsyncThrowingStream<Data, Error>.makeStream()
        let task = session.dataTask(with: request)
        task.delegate = BoundedResponse(limit: format.maximumBytes, chunks: continuation)
        defer { task.cancel() }
        task.resume()
        var data = Data()
        for try await chunk in chunks { data.append(chunk) }
        try Task.checkCancellation()
        guard let http = task.response as? HTTPURLResponse else { throw SyncError.invalidResponse }
        return HTTPReply(
            status: http.statusCode,
            data: data,
            etag: http.value(forHTTPHeaderField: "ETag"),
            retryAfter: http.value(forHTTPHeaderField: "Retry-After"),
            requestID: http.value(forHTTPHeaderField: "X-Request-Id"),
            contentType: http.value(forHTTPHeaderField: "Content-Type")
        )
    }
}

enum JSON {
    static func encode<T: Encodable>(_ value: T) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(value)
    }

    static func decode<T: Decodable>(_ type: T.Type, _ data: Data) throws -> T {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(type, from: data)
    }
}

/// O transporte padrão é criado no primeiro uso, fora do caminho de inicialização do app.
actor APIClient {
    nonisolated let baseURL: URL
    private var transport: (any Transport)?
    private let sleep: @Sendable (Duration) async throws -> Void
    private let now: @Sendable () -> Date
    private var blockedUntil: Date?

    init(
        baseURL: URL,
        transport: (any Transport)? = nil,
        now: @escaping @Sendable () -> Date = { Date() },
        sleep: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) }
    ) {
        self.baseURL = baseURL
        self.transport = transport
        self.now = now
        self.sleep = sleep
    }

    nonisolated func validateOrigin() throws {
        guard let host = baseURL.host, !host.isEmpty,
              (1...65535).contains(baseURL.port ?? 443),
              baseURL.user == nil, baseURL.password == nil,
              baseURL.fragment == nil, baseURL.query == nil,
              baseURL.path.isEmpty || baseURL.path == "/" else { throw SyncError.insecureEndpoint }
        if baseURL.scheme == "https" { return }
        #if DEBUG
        if baseURL.scheme == "http", ["localhost", "127.0.0.1", "[::1]", "::1"].contains(host) { return }
        #endif
        throw SyncError.insecureEndpoint
    }

    func request(
        _ path: String, token: String? = nil, body: Data? = nil, etag: String? = nil, method: String? = nil,
        acceptedStatuses: Set<Int> = [], timeoutInterval: TimeInterval? = nil, accept: ResponseFormat = .json
    ) async throws -> HTTPReply {
        try Task.checkCancellation()
        try validateOrigin()
        if let blockedUntil, blockedUntil > now() { throw SyncError.unavailable }
        let activeTransport = transport ?? SessionTransport()
        transport = activeTransport
        var request = URLRequest(url: baseURL.appendingPathComponent(path))
        if let timeoutInterval { request.timeoutInterval = timeoutInterval }
        request.httpMethod = method ?? (body == nil ? "GET" : "POST")
        request.setValue(accept.rawValue, forHTTPHeaderField: "Accept")
        if let token { request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        if let etag { request.setValue(etag, forHTTPHeaderField: "If-None-Match") }
        if let body {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = body
        }
        // Não repetir automaticamente operações sem garantia de idempotência.
        let retryLimit = request.httpMethod == "GET" ? 3 : 0
        for retry in 0...retryLimit {
            try Task.checkCancellation()
            var delay = 0.4 * pow(2.0, Double(retry)) * Double.random(in: 0.8...1.2)
            do {
                let reply = try await activeTransport.send(request)
                try Task.checkCancellation()
                if acceptedStatuses.contains(reply.status) { return reply }
                switch reply.status {
                case 200, 201: return reply
                case 304 where etag != nil && body == nil: return reply
                case 401: throw SyncError.unauthorized
                case 408, 425, 429, 500, 502, 503, 504:
                    if let minimum = retryDelay(reply.retryAfter), minimum > 0 {
                        let deadline = now().addingTimeInterval(minimum)
                        blockedUntil = max(blockedUntil ?? deadline, deadline)
                        delay = max(delay, minimum)
                    }
                    guard retry < retryLimit, delay <= 60 else { throw SyncError.status(reply.status) }
                default: throw SyncError.status(reply.status)
                }
            } catch let error as URLError {
                if error.code == .cancelled { throw CancellationError() }
                guard retry < retryLimit, [.timedOut, .networkConnectionLost, .cannotConnectToHost,
                                  .cannotFindHost, .dnsLookupFailed].contains(error.code)
                else { throw SyncError.unavailable }
            }
            try await sleep(.seconds(delay))
            if let blockedUntil, blockedUntil > now() { throw SyncError.unavailable }
        }
        throw SyncError.unavailable
    }

    private func retryDelay(_ value: String?) -> TimeInterval? {
        guard let value else { return nil }
        if let seconds = UInt32(value) { return TimeInterval(seconds) }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "EEE',' dd MMM yyyy HH':'mm':'ss zzz"
        return formatter.date(from: value)?.timeIntervalSince(now())
    }
}
