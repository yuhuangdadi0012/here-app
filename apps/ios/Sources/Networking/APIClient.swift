import Foundation

enum APIError: LocalizedError {
    case invalidResponse
    case server(String)

    var errorDescription: String? {
        switch self {
        case .invalidResponse:
            return "服务响应异常，请稍后再试。"
        case .server(let message):
            return message
        }
    }
}

struct Place: Codable, Identifiable, Hashable {
    let id: UUID
    let name: String
    let type: String
    let province: String?
    let city: String?
    let district: String?
    let address: String?
    let latitude: FlexibleDouble?
    let longitude: FlexibleDouble?
    let distanceMeters: Int?

    var subtitle: String {
        if let distanceMeters {
            return distanceMeters < 1_000
                ? "距离约 \(distanceMeters) 米"
                : String(format: "距离约 %.1f 公里", Double(distanceMeters) / 1_000)
        }

        return [city, district, address]
            .compactMap { $0 }
            .filter { !$0.isEmpty }
            .joined(separator: " · ")
    }
}

struct PlaceCollection: Decodable {
    let items: [Place]
}

struct PostSummary: Decodable, Identifiable {
    let id: UUID
    let title: String?
    let description: String?
    let status: String
    let visibility: String
    let publishedAt: String?
    let createdAt: String
    let likeCount: Int
    let commentCount: Int
    let shareCount: Int
    let latitude: FlexibleDouble?
    let longitude: FlexibleDouble?
    let user: PostUser
    let place: PostPlace?
    let mediaAssets: [PostMedia]
}

struct PostCollection: Decodable {
    let items: [PostSummary]
}

struct PostUser: Decodable {
    let id: UUID
    let nickname: String
    let avatarUrl: String?
}

struct PostPlace: Decodable {
    let id: UUID
    let name: String
    let province: String?
    let city: String?
    let district: String?
}

struct PostMedia: Decodable, Identifiable {
    let id: UUID
    let mediaType: String
    let originalUrl: String?
    let thumbnailUrl: String?
}

struct ProfileStats: Decodable {
    let followers: Int
    let following: Int
    let mutuals: Int
    let likes: Int
    let posts: Int

    static let empty = ProfileStats(followers: 0, following: 0, mutuals: 0, likes: 0, posts: 0)
}

struct FlexibleDouble: Codable, Hashable {
    let value: Double

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let number = try? container.decode(Double.self) {
            value = number
        } else {
            value = Double(try container.decode(String.self)) ?? 0
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(value)
    }
}

actor APIClient {
    static let shared = APIClient()

    nonisolated static let baseURL: URL = {
        let configuredURL = Bundle.main.object(forInfoDictionaryKey: "HereAPIBaseURL") as? String
        return URL(string: configuredURL ?? "http://127.0.0.1:3001/api")!
    }()
    private let baseURL = APIClient.baseURL
    private let decoder = JSONDecoder()

    func register(email: String, nickname: String, password: String) async throws -> AuthResponse {
        try await authRequest(
            path: "auth/register",
            body: ["email": email, "nickname": nickname, "password": password]
        )
    }

    func login(email: String, password: String) async throws -> AuthResponse {
        try await authRequest(
            path: "auth/login",
            body: ["email": email, "password": password]
        )
    }

    func searchPlaces(query: String) async throws -> [Place] {
        var components = URLComponents(url: baseURL.appendingPathComponent("places/search"), resolvingAgainstBaseURL: false)!
        components.queryItems = [URLQueryItem(name: "query", value: query)]
        return try await request(components.url!, as: PlaceCollection.self).items
    }

    func nearbyPlaces(latitude: Double, longitude: Double, radiusKm: Double = 10) async throws -> [Place] {
        var components = URLComponents(url: baseURL.appendingPathComponent("places/nearby"), resolvingAgainstBaseURL: false)!
        components.queryItems = [
            URLQueryItem(name: "latitude", value: String(latitude)),
            URLQueryItem(name: "longitude", value: String(longitude)),
            URLQueryItem(name: "radiusKm", value: String(radiusKm))
        ]
        return try await request(components.url!, as: PlaceCollection.self).items
    }

    func publicFeed() async throws -> [PostSummary] {
        try await request(baseURL.appendingPathComponent("posts/feed"), as: PostCollection.self).items
    }

    func myPosts(token: String) async throws -> [PostSummary] {
        var request = URLRequest(url: baseURL.appendingPathComponent("posts/mine"))
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        return try await self.request(request, as: PostCollection.self).items
    }

    func profileStats(token: String) async throws -> ProfileStats {
        var request = URLRequest(url: baseURL.appendingPathComponent("users/me/stats"))
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        return try await self.request(request, as: ProfileStats.self)
    }

    nonisolated static func mediaURL(for path: String?) -> URL? {
        guard let path, !path.isEmpty else { return nil }
        if let absoluteURL = URL(string: path), absoluteURL.scheme != nil { return absoluteURL }
        return URL(string: path, relativeTo: baseURL.deletingLastPathComponent())?.absoluteURL
    }

    func createPost(
        token: String,
        imageData: Data,
        mimeType: String,
        fileName: String,
        description: String,
        visibility: String,
        placeId: UUID
    ) async throws -> PostSummary {
        let boundary = "HereBoundary-\(UUID().uuidString)"
        var body = Data()
        body.appendFormField("type", value: "photo", boundary: boundary)
        body.appendFormField("placeId", value: placeId.uuidString, boundary: boundary)
        body.appendFormField("description", value: description, boundary: boundary)
        body.appendFormField("visibility", value: visibility, boundary: boundary)
        body.append("--\(boundary)\r\n")
        body.append("Content-Disposition: form-data; name=\"media\"; filename=\"\(fileName)\"\r\n")
        body.append("Content-Type: \(mimeType)\r\n\r\n")
        body.append(imageData)
        body.append("\r\n--\(boundary)--\r\n")

        var request = URLRequest(url: baseURL.appendingPathComponent("posts"))
        request.httpMethod = "POST"
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        request.httpBody = body
        return try await self.request(request, as: PostSummary.self)
    }

    private func authRequest(path: String, body: [String: String]) async throws -> AuthResponse {
        var request = URLRequest(url: baseURL.appendingPathComponent(path))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(body)
        return try await self.request(request, as: AuthResponse.self)
    }

    private func request<T: Decodable>(_ url: URL, as type: T.Type) async throws -> T {
        try await request(URLRequest(url: url), as: type)
    }

    private func request<T: Decodable>(_ request: URLRequest, as type: T.Type) async throws -> T {
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let response = response as? HTTPURLResponse else {
            throw APIError.invalidResponse
        }

        guard (200..<300).contains(response.statusCode) else {
            let message = (try? decoder.decode(ServerError.self, from: data).displayMessage)
                ?? "服务暂时不可用。"
            throw APIError.server(message)
        }

        return try decoder.decode(type, from: data)
    }
}

private struct ServerError: Decodable {
    let displayMessage: String

    private enum CodingKeys: String, CodingKey { case message }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        if let message = try? container.decode(String.self, forKey: .message) {
            displayMessage = message
        } else {
            displayMessage = try container.decode([String].self, forKey: .message).joined(separator: "\n")
        }
    }
}

private extension Data {
    mutating func append(_ string: String) {
        append(Data(string.utf8))
    }

    mutating func appendFormField(_ name: String, value: String, boundary: String) {
        append("--\(boundary)\r\n")
        append("Content-Disposition: form-data; name=\"\(name)\"\r\n\r\n")
        append("\(value)\r\n")
    }
}
