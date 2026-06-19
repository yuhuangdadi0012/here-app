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

    private let baseURL: URL = {
        let configuredURL = Bundle.main.object(forInfoDictionaryKey: "HereAPIBaseURL") as? String
        return URL(string: configuredURL ?? "http://127.0.0.1:3001/api")!
    }()
    private let decoder = JSONDecoder()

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

    private func request<T: Decodable>(_ url: URL, as type: T.Type) async throws -> T {
        let (data, response) = try await URLSession.shared.data(from: url)
        guard let response = response as? HTTPURLResponse else {
            throw APIError.invalidResponse
        }

        guard (200..<300).contains(response.statusCode) else {
            let message = (try? JSONDecoder().decode(ServerError.self, from: data).message)
                ?? "服务暂时不可用。"
            throw APIError.server(message)
        }

        return try decoder.decode(type, from: data)
    }
}

private struct ServerError: Decodable {
    let message: String
}
