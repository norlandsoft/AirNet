import Foundation

public enum MihomoClientError: LocalizedError {
    case invalidURL
    case httpError(Int, String)

    public var errorDescription: String? {
        switch self {
        case .invalidURL:
            return "内核控制接口地址无效"
        case .httpError(let code, let body):
            return "内核接口返回错误 (\(code))：\(body)"
        }
    }
}

public final class MihomoClient: Sendable {
    public let port: Int
    public let secret: String
    private let session: URLSession

    public init(port: Int, secret: String) {
        self.port = port
        self.secret = secret
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 8
        config.timeoutIntervalForResource = 15
        // Never route local controller traffic through the macOS system proxy!
        config.connectionProxyDictionary = [:]
        self.session = URLSession(configuration: config)
    }

    private func makeRequest(path: String, method: String = "GET", queryItems: [URLQueryItem]? = nil, body: Data? = nil) throws -> URLRequest {
        var components = URLComponents()
        components.scheme = "http"
        components.host = "127.0.0.1"
        components.port = port
        components.path = path
        components.queryItems = queryItems
        guard let url = components.url else {
            throw MihomoClientError.invalidURL
        }
        var req = URLRequest(url: url)
        req.httpMethod = method
        if !secret.isEmpty {
            req.setValue("Bearer \(secret)", forHTTPHeaderField: "Authorization")
        }
        if let body {
            req.httpBody = body
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        return req
    }

    private func perform(_ req: URLRequest) async throws -> Data {
        let (data, response) = try await session.data(for: req)
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            let text = String(data: data, encoding: .utf8) ?? ""
            throw MihomoClientError.httpError(http.statusCode, text)
        }
        return data
    }

    public func fetchVersion() async throws -> MihomoVersionResponse {
        let req = try makeRequest(path: "/version")
        let data = try await perform(req)
        return try JSONDecoder().decode(MihomoVersionResponse.self, from: data)
    }

    public func reloadConfig(path: String) async throws {
        let payload = try JSONSerialization.data(withJSONObject: ["path": path])
        let req = try makeRequest(
            path: "/configs",
            method: "PUT",
            queryItems: [URLQueryItem(name: "force", value: "true")],
            body: payload
        )
        _ = try await perform(req)
    }

    public func patchMode(_ mode: ProxyMode) async throws {
        let payload = try JSONSerialization.data(withJSONObject: ["mode": mode.rawValue])
        let req = try makeRequest(path: "/configs", method: "PATCH", body: payload)
        _ = try await perform(req)
    }

    public func fetchProxies() async throws -> [String: MihomoProxyNode] {
        let req = try makeRequest(path: "/proxies")
        let data = try await perform(req)
        let decoded = try JSONDecoder().decode(MihomoProxiesResponse.self, from: data)
        return decoded.proxies
    }

    public func selectProxy(group: String, node: String) async throws {
        let encodedGroup = group.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? group
        let payload = try JSONSerialization.data(withJSONObject: ["name": node])
        let req = try makeRequest(path: "/proxies/\(encodedGroup)", method: "PUT", body: payload)
        _ = try await perform(req)
    }

    public func testProxyDelay(
        name: String,
        testURL: String = "https://www.gstatic.com/generate_204",
        timeoutMs: Int = 5000
    ) async throws -> Int {
        let encodedName = name.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? name
        let req = try makeRequest(
            path: "/proxies/\(encodedName)/delay",
            queryItems: [
                URLQueryItem(name: "url", value: testURL),
                URLQueryItem(name: "timeout", value: String(timeoutMs))
            ]
        )
        let data = try await perform(req)
        let decoded = try JSONDecoder().decode(MihomoDelayResponse.self, from: data)
        return decoded.delay
    }

    public func fetchConnections() async throws -> MihomoConnectionsSnapshot {
        let req = try makeRequest(path: "/connections")
        let data = try await perform(req)
        return try JSONDecoder().decode(MihomoConnectionsSnapshot.self, from: data)
    }

    public func closeConnection(id: String) async throws {
        let req = try makeRequest(path: "/connections/\(id)", method: "DELETE")
        _ = try await perform(req)
    }

    public func closeAllConnections() async throws {
        let req = try makeRequest(path: "/connections", method: "DELETE")
        _ = try await perform(req)
    }

    public func fetchRuntimeRules() async throws -> [MihomoRuntimeRule] {
        let req = try makeRequest(path: "/rules")
        let data = try await perform(req)
        let decoded = try JSONDecoder().decode(MihomoRulesResponse.self, from: data)
        return decoded.rules
    }

    /// Streams real-time upload/download bytes-per-second via WebSocket.
    public func streamTraffic() -> AsyncStream<MihomoTrafficSample> {
        AsyncStream { continuation in
            var components = URLComponents()
            components.scheme = "ws"
            components.host = "127.0.0.1"
            components.port = port
            components.path = "/traffic"
            if !secret.isEmpty {
                components.queryItems = [URLQueryItem(name: "token", value: secret)]
            }
            guard let url = components.url else {
                continuation.finish()
                return
            }

            let wsTask = session.webSocketTask(with: url)
            wsTask.resume()

            let reader = Task {
                while !Task.isCancelled {
                    do {
                        let msg = try await wsTask.receive()
                        let data: Data?
                        switch msg {
                        case .string(let str): data = str.data(using: .utf8)
                        case .data(let d): data = d
                        @unknown default: data = nil
                        }
                        if let data, let sample = try? JSONDecoder().decode(MihomoTrafficSample.self, from: data) {
                            continuation.yield(sample)
                        }
                    } catch {
                        break
                    }
                }
                wsTask.cancel(with: .normalClosure, reason: nil)
                continuation.finish()
            }

            continuation.onTermination = { _ in
                reader.cancel()
                wsTask.cancel(with: .normalClosure, reason: nil)
            }
        }
    }
}
