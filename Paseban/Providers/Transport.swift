import Foundation
import Network

typealias Object = [String: Any]

enum ClientError: LocalizedError {
    case keychain, endpoint, invalidResponse, network, http(Int), noModel, interrupted
    var errorDescription: String? {
        switch self {
        case .keychain: String(localized: "The Keychain is unavailable. Unlock your phone and try again.")
        case .endpoint: String(localized: "Use HTTPS or a keyless local address. Remove credentials, queries and fragments.")
        case .invalidResponse: String(localized: "The server returned an unexpected response.")
        case .network: String(localized: "Could not connect. Check the address and network.")
        case .http(let code): String(localized: "Provider returned HTTP \(code). Check the key, model and quota.")
        case .noModel: String(localized: "Choose an enabled model first.")
        case .interrupted: String(localized: "The connection closed before the reply finished.")
        }
    }
}

func errorText(_ error: Error) -> String {
    (error as? ClientError)?.localizedDescription ?? ClientError.network.localizedDescription
}

private final class NoRedirect: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest) async -> URLRequest? { nil }
}

struct Endpoint: Sendable {
    let base: URL
    private let key: String
    static let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 90
        config.timeoutIntervalForResource = 900
        config.httpShouldSetCookies = false
        config.urlCache = nil
        config.urlCredentialStorage = nil
        return URLSession(configuration: config, delegate: NoRedirect(), delegateQueue: nil)
    }()

    init(_ address: String, _ key: String) throws {
        guard let url = URL(string: address, encodingInvalidCharacters: false),
              let host = url.host?.lowercased(), !host.isEmpty,
              url.user == nil, url.password == nil, url.query == nil, url.fragment == nil,
              key.rangeOfCharacter(from: .controlCharacters) == nil else { throw ClientError.endpoint }
        let ip = host.split(separator: ".").compactMap { UInt8($0) }
        let local = host.hasSuffix(".local") || host == "localhost" ||
            (IPv4Address(host) != nil && ip.count == 4 &&
             (ip[0] == 10 || ip[0] == 127 || ip[0...1] == [192,168] ||
              (ip[0] == 172 && (16...31).contains(ip[1]))))
        guard url.scheme == "https" || (url.scheme == "http" && local && key.isEmpty) else {
            throw ClientError.endpoint
        }
        self.base = url
        self.key = key
    }

    func request(_ route: String, _ body: Object? = nil, claude: Bool = false) throws -> URLRequest {
        var r = URLRequest(url: base.appendingPathComponent(route))
        if let body {
            r.httpMethod = "POST"
            r.httpBody = try JSONSerialization.data(withJSONObject: body)
            r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        if claude { r.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version") }
        if !key.isEmpty {
            r.setValue(claude ? key : "Bearer \(key)", forHTTPHeaderField: claude ? "x-api-key" : "Authorization")
        }
        return r
    }

    static func check(_ response: URLResponse) throws {
        guard let http = response as? HTTPURLResponse else { throw ClientError.invalidResponse }
        guard (200...299).contains(http.statusCode) else { throw ClientError.http(http.statusCode) }
    }

    static func fetch(_ request: URLRequest) async throws -> Object {
        let (data, response) = try await session.data(for: request)
        try check(response)
        guard let json = try JSONSerialization.jsonObject(with: data) as? Object,
              json["error"] == nil else { throw ClientError.invalidResponse }
        return json
    }
}
