//
//  MatrixPushClient.swift
//  Notification Service Extension
//
//  Messenger: die wenigen Client-Server-Aufrufe, die die Extension braucht.
//  Kurze Timeouts, damit alles im Zeitbudget der Extension (~25 s) bleibt.
//

import Foundation

struct MatrixCredentials {
    let homeserver: URL
    let accessToken: String
    let userId: String
}

final class MatrixPushClient {

    enum Failure: Error { case http(Int), invalidResponse, invalidUrl }

    private let credentials: MatrixCredentials
    private let session: URLSession

    init(credentials: MatrixCredentials, requestTimeout: TimeInterval = 5) {
        self.credentials = credentials
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = requestTimeout
        config.timeoutIntervalForResource = requestTimeout + 3
        config.waitsForConnectivity = false
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        session = URLSession(configuration: config)
    }

    deinit { session.invalidateAndCancel() }

    /// GET /rooms/{roomId}/event/{eventId}
    func event(roomId: String, eventId: String) async throws -> [String: Any] {
        try await json(path: "/_matrix/client/v3/rooms/\(Self.encode(roomId))/event/\(Self.encode(eventId))")
    }

    /// Inhalt eines State-Events, nil wenn es keins gibt (404).
    func stateContent(roomId: String, type: String, stateKey: String = "") async throws
        -> [String: Any]?
    {
        do {
            return try await json(
                path: "/_matrix/client/v3/rooms/\(Self.encode(roomId))/state/\(Self.encode(type))/\(Self.encode(stateKey))"
            )
        } catch Failure.http(404) {
            return nil
        }
    }

    /// Globales Profil (displayname, avatar_url).
    func profile(userId: String) async throws -> [String: Any] {
        try await json(path: "/_matrix/client/v3/profile/\(Self.encode(userId))")
    }

    /// To-Device-Nachrichten nach dem Stand `since` der App, ohne Räume,
    /// Präsenz und Account-Daten. Den neuen Stand übernimmt niemand: Synapse
    /// hält die Nachrichten, bis die App selbst mit einem späteren Stand syncht.
    func pendingToDevice(since: String) async throws -> [[String: Any]] {
        let filter = #"{"room":{"rooms":[],"account_data":{"not_types":["*"]}},"presence":{"not_types":["*"]},"account_data":{"not_types":["*"]}}"#
        let data = try await data(
            path: "/_matrix/client/v3/sync",
            query: [
                URLQueryItem(name: "since", value: since),
                URLQueryItem(name: "timeout", value: "0"),
                URLQueryItem(name: "set_presence", value: "offline"),
                URLQueryItem(name: "filter", value: filter),
            ]
        )
        guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        else { throw Failure.invalidResponse }
        return (object["to_device"] as? [String: Any])?["events"] as? [[String: Any]] ?? []
    }

    /// Kleines Vorschaubild (authentifizierte Medien, Matrix 1.11).
    func thumbnail(mxc: String, size: Int = 96) async throws -> Data {
        let parts = mxc.replacingOccurrences(of: "mxc://", with: "").split(separator: "/")
        guard mxc.hasPrefix("mxc://"), parts.count == 2 else { throw Failure.invalidUrl }
        let path = "/_matrix/client/v1/media/thumbnail/\(Self.encode(String(parts[0])))/\(Self.encode(String(parts[1])))"
        return try await data(
            path: path,
            query: [
                URLQueryItem(name: "width", value: "\(size)"),
                URLQueryItem(name: "height", value: "\(size)"),
                URLQueryItem(name: "method", value: "crop"),
            ]
        )
    }

    private func json(path: String) async throws -> [String: Any] {
        let data = try await data(path: path)
        guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw Failure.invalidResponse
        }
        return object
    }

    private func data(path: String, query: [URLQueryItem] = []) async throws -> Data {
        guard var components = URLComponents(
            url: credentials.homeserver, resolvingAgainstBaseURL: false
        ) else { throw Failure.invalidUrl }
        let basePath = components.percentEncodedPath
            .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        components.percentEncodedPath = (basePath.isEmpty ? "" : "/" + basePath) + path
        if !query.isEmpty { components.queryItems = query }
        guard let url = components.url else { throw Failure.invalidUrl }

        var request = URLRequest(url: url)
        request.setValue("Bearer \(credentials.accessToken)", forHTTPHeaderField: "Authorization")
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw Failure.invalidResponse }
        guard (200..<300).contains(http.statusCode) else { throw Failure.http(http.statusCode) }
        return data
    }

    /// Prozent-Kodierung für ein Pfadsegment (Raum-IDs enthalten `!` und `:`,
    /// Event-IDs `$`, `+` und `/`).
    static func encode(_ segment: String) -> String {
        let allowed = CharacterSet(
            charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~"
        )
        return segment.addingPercentEncoding(withAllowedCharacters: allowed) ?? segment
    }
}
