import Foundation

enum APIError: LocalizedError {
    case invalidResponse
    case unauthorized(String)
    case server(String)

    var errorDescription: String? {
        switch self {
        case .invalidResponse:
            return "服务响应异常，请稍后再试。"
        case .unauthorized(let message):
            return message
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
    let contentType: String?
    let locationVisibilityMode: String?
    let shotAt: String?
    let publishedAt: String?
    let createdAt: String
    let likeCount: Int
    let commentCount: Int
    let shareCount: Int
    let latitude: FlexibleDouble?
    let longitude: FlexibleDouble?
    let distanceMeters: Int?
    let user: PostUser
    let place: PostPlace?
    let mediaAssets: [PostMedia]
    let locked: Bool?
    let accessQuestion: String?
    let liked: Bool?
    let recommendation: PostRecommendation?
}

struct PostCollection: Decodable {
    let items: [PostSummary]
}

struct PostUser: Decodable, Identifiable {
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
    let hlsUrl: String?
    let duration: Int?
    let status: String?
}

struct PostRecommendation: Decodable {
    let recommendationId: UUID
    let sessionId: UUID
    let position: Int
    let source: String
    let reason: String
    let algorithmVersion: String
    let experimentVariant: String
    let exploration: Bool
}

struct ProfileStats: Decodable {
    let followers: Int
    let following: Int
    let mutuals: Int
    let likes: Int
    let posts: Int

    static let empty = ProfileStats(followers: 0, following: 0, mutuals: 0, likes: 0, posts: 0)
}

struct SocialUser: Decodable, Identifiable {
    let id: UUID
    let nickname: String
    let avatarUrl: String?
    let bio: String?
    let city: String?
    let hereId: String?
    let gender: String?
    let birthday: String?
    let interests: [String]?
    let isFollowing: Bool?
    let followsYou: Bool?
}

struct SocialUserCollection: Decodable { let items: [SocialUser] }
struct LikeResult: Decodable { let liked: Bool; let likeCount: Int }
struct ShareResult: Decodable { let shareCount: Int }

struct CommentItem: Decodable, Identifiable {
    let id: UUID
    let text: String
    let createdAt: String
    let parentId: UUID?
    let likeCount: Int
    let liked: Bool
    let user: PostUser
    let parent: CommentParent?
}

struct CommentParent: Decodable {
    let id: UUID
    let user: PostUser
}

struct CommentCollection: Decodable { let items: [CommentItem] }
struct CommentLikeResult: Decodable { let liked: Bool; let likeCount: Int }

struct PublicProfile: Decodable {
    let user: SocialUser
    let stats: ProfileStats
    let isFollowing: Bool
    let posts: [PostSummary]
}

struct ConversationReference: Decodable { let id: UUID }

struct MessageItem: Decodable, Identifiable {
    let id: UUID
    let text: String?
    let createdAt: String
    let sender: PostUser
    let post: PostSummary?
    let messageType: String?
    let audioUrl: String?
    let audioDurationMs: Int?
}

struct MessageCollection: Decodable { let items: [MessageItem] }

struct ConversationSummary: Decodable, Identifiable {
    let id: UUID
    let participants: [SocialUser]
    let lastMessage: MessageItem?
    let unreadCount: Int
    let updatedAt: String
}

struct ConversationCollection: Decodable { let items: [ConversationSummary] }

struct NotificationItem: Decodable, Identifiable {
    let id: UUID
    let type: String
    let title: String
    let body: String
    let isRead: Bool
    let createdAt: String
    let actor: PostUser?
}

struct NotificationCollection: Decodable {
    let items: [NotificationItem]
    let unreadCount: Int
}

struct PlacePostCollection: Decodable {
    let place: Place
    let items: [PostSummary]
}

struct PlaceTimeline: Decodable {
    let place: Place
    let stats: PlaceTimelineStats
    let collected: Bool
    let relationships: PlaceRelationships
    let buckets: PlaceTimelineBuckets
    let latest: [PostSummary]
    let hot: [PostSummary]
    let mine: [PostSummary]
    let publicHistory: [PostSummary]
}

struct PlaceRelationships: Decodable {
    let favorite: Bool
    let wantToGo: Bool
    let visited: Bool
    let visitedManually: Bool?
}

struct PlaceLibrary: Decodable {
    let items: [PlaceLibraryItem]
    let counts: PlaceLibraryCounts
}

struct PlaceLibraryItem: Decodable, Identifiable {
    let place: Place
    let states: PlaceRelationships
    let lastVisitedAt: String?
    let postCount: Int
    var id: UUID { place.id }
}

struct PlaceLibraryCounts: Decodable {
    let visited: Int
    let favorites: Int
    let wantToGo: Int
}

struct MemoryDigest: Decodable {
    let generatedAt: String
    let onThisDay: [PostSummary]
    let thisMonth: [PostSummary]
    let years: [MemoryYearSummary]

    var itemCount: Int { onThisDay.count + thisMonth.count + years.count }
}

struct MemoryYearSummary: Decodable, Identifiable {
    let year: Int
    let postCount: Int
    let placeCount: Int
    let cities: [String]
    let coverPost: PostSummary?
    var id: Int { year }
}

struct PlaceTimelineStats: Decodable {
    let postCount: Int
    let collectionCount: Int
    let hiddenCount: Int?
}

struct PlaceTimelineBuckets: Decodable {
    let today: Int
    let week: Int
    let month: Int
    let year: Int
    let all: Int
    let years: [PlaceTimelineYear]
}

struct PlaceTimelineYear: Decodable, Identifiable {
    let year: Int
    let count: Int
    var id: Int { year }
}

struct PlaceCollectionResult: Decodable {
    let type: String
    let active: Bool
    let collected: Bool
}
struct DeletedPostResult: Decodable { let deleted: Bool }

struct MapClusterCollection: Decodable {
    let items: [MapClusterSummary]
}

struct MapClusterSummary: Decodable, Identifiable {
    let gridId: String
    let latitude: FlexibleDouble
    let longitude: FlexibleDouble
    let count: Int
    let dominantPlace: PostPlace?
    let previewMedia: PostMedia?
    let previewPost: PostSummary?

    var id: String { gridId }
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
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-HereMockNetworkFailure") {
            return URL(string: "http://127.0.0.1:9/api")!
        }
        #endif
        let configuredURL = Bundle.main.object(forInfoDictionaryKey: "HereAPIBaseURL") as? String
        return URL(string: configuredURL ?? "http://127.0.0.1:3001/api")!
    }()
    private let baseURL = APIClient.baseURL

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

    func placePosts(token: String?, placeId: UUID, query: String = "", sort: String = "newest", from: Date? = nil, to: Date? = nil) async throws -> [PostSummary] {
        var components = URLComponents(url: baseURL.appendingPathComponent("posts/place/\(placeId.uuidString)"), resolvingAgainstBaseURL: false)!
        var items = [URLQueryItem(name: "sort", value: sort)]
        if !query.isEmpty { items.append(.init(name: "query", value: query)) }
        if let from { items.append(.init(name: "from", value: from.ISO8601Format())) }
        if let to { items.append(.init(name: "to", value: to.ISO8601Format())) }
        components.queryItems = items
        var request = URLRequest(url: components.url!)
        if let token { request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        return try await self.request(request, as: PlacePostCollection.self).items
    }

    func unlockPost(token: String, postId: UUID, answer: String) async throws {
        _ = try await authorizedJSONRequest(path: "posts/\(postId.uuidString)/unlock", token: token, body: ["answer": answer], as: UnlockResult.self)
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

    func createCustomPlace(token: String, name: String, latitude: Double, longitude: Double) async throws -> Place {
        try await authorizedAnyJSONRequest(
            path: "places/custom",
            token: token,
            method: "POST",
            body: [
                "name": name,
                "type": "custom",
                "latitude": latitude,
                "longitude": longitude,
                "address": String(format: "%.5f, %.5f", latitude, longitude)
            ],
            as: Place.self
        )
    }

    func publicFeed(
        token: String? = nil,
        sessionId: UUID? = nil,
        latitude: Double? = nil,
        longitude: Double? = nil,
        limit: Int = 20
    ) async throws -> [PostSummary] {
        var components = URLComponents(url: baseURL.appendingPathComponent("posts/feed"), resolvingAgainstBaseURL: false)!
        var queryItems = [URLQueryItem(name: "limit", value: String(limit))]
        if let sessionId { queryItems.append(.init(name: "sessionId", value: sessionId.uuidString)) }
        if let latitude { queryItems.append(.init(name: "latitude", value: String(latitude))) }
        if let longitude { queryItems.append(.init(name: "longitude", value: String(longitude))) }
        components.queryItems = queryItems
        var request = URLRequest(url: components.url!)
        if let token { request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        return try await self.request(request, as: PostCollection.self).items
    }

    func nearbyPosts(
        latitude: Double,
        longitude: Double,
        radiusKm: Double = 200,
        timeRange: String = "all",
        sort: String = "hot",
        token: String? = nil
    ) async throws -> [PostSummary] {
        var components = URLComponents(url: baseURL.appendingPathComponent("posts/nearby"), resolvingAgainstBaseURL: false)!
        components.queryItems = [
            URLQueryItem(name: "latitude", value: String(latitude)),
            URLQueryItem(name: "longitude", value: String(longitude)),
            URLQueryItem(name: "radiusKm", value: String(radiusKm)),
            URLQueryItem(name: "timeRange", value: timeRange),
            URLQueryItem(name: "sort", value: sort)
        ]
        var request = URLRequest(url: components.url!)
        if let token { request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        return try await self.request(request, as: PostCollection.self).items
    }

    func mapClusters(
        north: Double,
        south: Double,
        east: Double,
        west: Double,
        zoom: Double,
        timeRange: String = "all",
        sort: String = "hot",
        token: String? = nil
    ) async throws -> [MapClusterSummary] {
        var components = URLComponents(url: baseURL.appendingPathComponent("posts/map-clusters"), resolvingAgainstBaseURL: false)!
        components.queryItems = [
            URLQueryItem(name: "north", value: String(north)),
            URLQueryItem(name: "south", value: String(south)),
            URLQueryItem(name: "east", value: String(east)),
            URLQueryItem(name: "west", value: String(west)),
            URLQueryItem(name: "zoom", value: String(zoom)),
            URLQueryItem(name: "timeRange", value: timeRange),
            URLQueryItem(name: "sort", value: sort)
        ]
        var request = URLRequest(url: components.url!)
        if let token { request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        return try await self.request(request, as: MapClusterCollection.self).items
    }

    func followingFeed(token: String) async throws -> [PostSummary] {
        try await authorizedRequest(path: "posts/following", token: token, as: PostCollection.self).items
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

    func me(token: String) async throws -> UserProfile {
        try await authorizedRequest(path: "users/me", token: token, as: UserProfile.self)
    }

    func socialUsers(token: String, kind: String) async throws -> [SocialUser] {
        try await authorizedRequest(path: "users/me/\(kind)", token: token, as: SocialUserCollection.self).items
    }

    func publicProfile(token: String, userId: UUID) async throws -> PublicProfile {
        try await authorizedRequest(path: "users/\(userId.uuidString)/profile", token: token, as: PublicProfile.self)
    }

    func toggleFollow(token: String, userId: UUID) async throws -> Bool {
        struct Result: Decodable { let following: Bool }
        let result = try await authorizedRequest(path: "users/\(userId.uuidString)/follow", token: token, method: "POST", as: Result.self)
        return result.following
    }

    func toggleLike(token: String, postId: UUID) async throws -> LikeResult {
        try await authorizedRequest(path: "posts/\(postId.uuidString)/like", token: token, method: "POST", as: LikeResult.self)
    }

    func comments(postId: UUID, token: String? = nil) async throws -> [CommentItem] {
        var request = URLRequest(url: baseURL.appendingPathComponent("posts/\(postId.uuidString)/comments"))
        if let token { request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        return try await self.request(request, as: CommentCollection.self).items
    }

    func addComment(token: String, postId: UUID, text: String, parentId: UUID? = nil) async throws -> CommentItem {
        var body: [String: Any] = ["text": text]
        if let parentId { body["parentId"] = parentId.uuidString }
        return try await authorizedAnyJSONRequest(
            path: "posts/\(postId.uuidString)/comments",
            token: token,
            method: "POST",
            body: body,
            as: CommentItem.self
        )
    }

    func toggleCommentLike(token: String, commentId: UUID) async throws -> CommentLikeResult {
        try await authorizedRequest(
            path: "posts/comments/\(commentId.uuidString)/like",
            token: token,
            method: "POST",
            as: CommentLikeResult.self
        )
    }

    func registerShare(token: String, postId: UUID) async throws -> ShareResult {
        try await authorizedRequest(path: "posts/\(postId.uuidString)/share", token: token, method: "POST", as: ShareResult.self)
    }

    func placeTimeline(token: String?, placeId: UUID, range: String = "all", year: Int? = nil) async throws -> PlaceTimeline {
        var components = URLComponents(url: baseURL.appendingPathComponent("places/\(placeId.uuidString)/timeline"), resolvingAgainstBaseURL: false)!
        var items = [URLQueryItem(name: "range", value: range)]
        if let year { items.append(.init(name: "year", value: String(year))) }
        components.queryItems = items
        var request = URLRequest(url: components.url!)
        if let token { request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        return try await self.request(request, as: PlaceTimeline.self)
    }

    func togglePlaceCollection(token: String, placeId: UUID, type: String = "favorite") async throws -> Bool {
        var components = URLComponents(
            url: baseURL.appendingPathComponent("places/\(placeId.uuidString)/collection"),
            resolvingAgainstBaseURL: false
        )!
        components.queryItems = [URLQueryItem(name: "type", value: type)]
        var request = URLRequest(url: components.url!)
        request.httpMethod = "POST"
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        return try await self.request(request, as: PlaceCollectionResult.self).active
    }

    func placeLibrary(token: String) async throws -> PlaceLibrary {
        try await authorizedRequest(path: "places/me/library", token: token, as: PlaceLibrary.self)
    }

    func memoryDigest(token: String) async throws -> MemoryDigest {
        try await authorizedRequest(path: "places/me/memories", token: token, as: MemoryDigest.self)
    }

    func trackFeedEvent(
        token: String,
        postId: UUID,
        eventType: String,
        durationMs: Int? = nil,
        recommendation: PostRecommendation? = nil,
        watchTimeMs: Int? = nil,
        mediaDurationMs: Int? = nil,
        watchRatio: Double? = nil,
        metadata: [String: Any]? = nil
    ) async throws {
        var body: [String: Any] = ["eventType": eventType]
        if let durationMs { body["durationMs"] = durationMs }
        if let recommendation {
            body["sessionId"] = recommendation.sessionId.uuidString
            body["recommendationId"] = recommendation.recommendationId.uuidString
            body["feedPosition"] = recommendation.position
        }
        if let watchTimeMs { body["watchTimeMs"] = watchTimeMs }
        if let mediaDurationMs { body["mediaDurationMs"] = mediaDurationMs }
        if let watchRatio { body["watchRatio"] = watchRatio }
        if let metadata { body["metadata"] = metadata }
        _ = try await authorizedAnyJSONRequest(
            path: "posts/\(postId.uuidString)/events",
            token: token,
            method: "POST",
            body: body,
            as: EventReference.self
        )
    }

    func notifications(token: String) async throws -> NotificationCollection {
        try await authorizedRequest(path: "notifications", token: token, as: NotificationCollection.self)
    }

    func markNotificationsRead(token: String) async throws {
        _ = try await authorizedRequest(path: "notifications/read-all", token: token, method: "PATCH", as: UpdatedResult.self)
    }

    func updateSettings(
        token: String,
        defaultPrivacy: String,
        allowNearbyDiscovery: Bool,
        preciseLocationWarning: Bool,
        messagePrivacy: String,
        memoryReminders: Bool
    ) async throws -> UserProfile {
        try await authorizedAnyJSONRequest(
            path: "users/me",
            token: token,
            method: "PATCH",
            body: [
                "defaultPrivacy": defaultPrivacy,
                "allowNearbyDiscovery": allowNearbyDiscovery,
                "preciseLocationWarning": preciseLocationWarning,
                "messagePrivacy": messagePrivacy,
                "memoryReminders": memoryReminders
            ],
            as: UserProfile.self
        )
    }

    func updateProfile(token: String, nickname: String, bio: String, gender: String, birthday: Date?, interests: [String]) async throws -> UserProfile {
        var body: [String: Any] = ["nickname": nickname, "bio": bio, "gender": gender, "interests": interests]
        if let birthday { body["birthday"] = birthday.ISO8601Format() }
        return try await authorizedAnyJSONRequest(path: "users/me", token: token, method: "PATCH", body: body, as: UserProfile.self)
    }

    func uploadAvatar(token: String, data: Data) async throws -> UserProfile {
        let boundary = "HereAvatar-\(UUID().uuidString)"
        var body = Data()
        body.append("--\(boundary)\r\n")
        body.append("Content-Disposition: form-data; name=\"avatar\"; filename=\"avatar.jpg\"\r\n")
        body.append("Content-Type: image/jpeg\r\n\r\n")
        body.append(data)
        body.append("\r\n--\(boundary)--\r\n")
        var request = URLRequest(url: baseURL.appendingPathComponent("users/me/avatar"))
        request.httpMethod = "POST"
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        request.httpBody = body
        return try await self.request(request, as: UserProfile.self)
    }

    func report(token: String, targetType: String, targetId: UUID, reason: String) async throws {
        _ = try await authorizedAnyJSONRequest(
            path: "safety/reports",
            token: token,
            method: "POST",
            body: ["targetType": targetType, "targetId": targetId.uuidString, "reason": reason],
            as: ReportReference.self
        )
    }

    func toggleBlock(token: String, userId: UUID) async throws -> Bool {
        let result = try await authorizedRequest(
            path: "safety/blocks/\(userId.uuidString)", token: token, method: "POST", as: BlockResult.self
        )
        return result.blocked
    }

    func blockedUsers(token: String) async throws -> [SocialUser] {
        try await authorizedRequest(path: "safety/blocks", token: token, as: SocialUserCollection.self).items
    }

    func deleteAccount(token: String) async throws {
        _ = try await authorizedRequest(path: "users/me", token: token, method: "DELETE", as: DeletedResult.self)
    }

    func conversations(token: String) async throws -> [ConversationSummary] {
        try await authorizedRequest(path: "messages/conversations", token: token, as: ConversationCollection.self).items
    }

    func directConversation(token: String, userId: UUID) async throws -> UUID {
        try await authorizedRequest(
            path: "messages/direct/\(userId.uuidString)",
            token: token,
            method: "POST",
            as: ConversationReference.self
        ).id
    }

    func messages(token: String, conversationId: UUID) async throws -> [MessageItem] {
        try await authorizedRequest(path: "messages/conversations/\(conversationId.uuidString)", token: token, as: MessageCollection.self).items
    }

    func sendMessage(token: String, conversationId: UUID, text: String? = nil, postId: UUID? = nil) async throws -> MessageItem {
        var body: [String: String] = [:]
        if let text, !text.isEmpty { body["text"] = text }
        if let postId { body["postId"] = postId.uuidString }
        return try await authorizedJSONRequest(
            path: "messages/conversations/\(conversationId.uuidString)",
            token: token,
            body: body,
            as: MessageItem.self
        )
    }

    func sendVoice(token: String, conversationId: UUID, data: Data, durationMs: Int) async throws -> MessageItem {
        let boundary = "HereVoice-\(UUID().uuidString)"
        var body = Data()
        body.appendFormField("durationMs", value: String(durationMs), boundary: boundary)
        body.append("--\(boundary)\r\n")
        body.append("Content-Disposition: form-data; name=\"audio\"; filename=\"voice.m4a\"\r\n")
        body.append("Content-Type: audio/mp4\r\n\r\n")
        body.append(data)
        body.append("\r\n--\(boundary)--\r\n")
        var request = URLRequest(url: baseURL.appendingPathComponent("messages/conversations/\(conversationId.uuidString)/voice"))
        request.httpMethod = "POST"
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        request.httpBody = body
        return try await self.request(request, as: MessageItem.self)
    }

    nonisolated static func mediaURL(for path: String?) -> URL? {
        guard let path, !path.isEmpty else { return nil }
        if let absoluteURL = URL(string: path), absoluteURL.scheme != nil { return absoluteURL }
        return URL(string: path, relativeTo: baseURL.deletingLastPathComponent())?.absoluteURL
    }

    nonisolated static func realtimeURL(token: String) -> URL? {
        var components = URLComponents(url: baseURL.deletingLastPathComponent(), resolvingAgainstBaseURL: false)
        let usesTLS = components?.scheme == "https"
        components?.scheme = usesTLS ? "wss" : "ws"
        components?.path = "/realtime"
        components?.queryItems = [URLQueryItem(name: "token", value: token)]
        return components?.url
    }

    func createPost(
        token: String,
        publishRequestId: UUID,
        mediaData: Data,
        mimeType: String,
        fileName: String,
        mediaType: String,
        description: String,
        visibility: String,
        placeId: UUID,
        shotAt: Date,
        accessQuestion: String? = nil,
        accessAnswer: String? = nil,
        selectedViewerIds: [UUID] = [],
        contentType: String = "daily",
        locationVisibilityMode: String = "precise",
        onProgress: (@MainActor (Double) -> Void)? = nil
    ) async throws -> PostSummary {
        let boundary = "HereBoundary-\(UUID().uuidString)"
        var body = Data()
        body.appendFormField("publishRequestId", value: publishRequestId.uuidString, boundary: boundary)
        body.appendFormField("type", value: mediaType, boundary: boundary)
        body.appendFormField("contentType", value: contentType, boundary: boundary)
        body.appendFormField("placeId", value: placeId.uuidString, boundary: boundary)
        body.appendFormField("description", value: description, boundary: boundary)
        body.appendFormField("visibility", value: visibility, boundary: boundary)
        body.appendFormField("locationVisibilityMode", value: locationVisibilityMode, boundary: boundary)
        body.appendFormField("shotAt", value: shotAt.ISO8601Format(), boundary: boundary)
        if let accessQuestion { body.appendFormField("accessQuestion", value: accessQuestion, boundary: boundary) }
        if let accessAnswer { body.appendFormField("accessAnswer", value: accessAnswer, boundary: boundary) }
        if !selectedViewerIds.isEmpty {
            let encoded = try JSONEncoder().encode(selectedViewerIds.map(\.uuidString))
            body.appendFormField("selectedViewerIds", value: String(decoding: encoded, as: UTF8.self), boundary: boundary)
        }
        body.append("--\(boundary)\r\n")
        body.append("Content-Disposition: form-data; name=\"media\"; filename=\"\(fileName)\"\r\n")
        body.append("Content-Type: \(mimeType)\r\n\r\n")
        body.append(mediaData)
        body.append("\r\n--\(boundary)--\r\n")

        var request = URLRequest(url: baseURL.appendingPathComponent("posts"))
        request.httpMethod = "POST"
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        return try await upload(request, body: body, as: PostSummary.self, onProgress: onProgress)
    }

    func updatePostPrivacy(
        token: String,
        postId: UUID,
        visibility: String,
        locationVisibilityMode: String,
        accessQuestion: String? = nil,
        accessAnswer: String? = nil,
        selectedViewerIds: [UUID] = []
    ) async throws -> PostSummary {
        var body: [String: Any] = [
            "visibility": visibility,
            "locationVisibilityMode": locationVisibilityMode
        ]
        if let accessQuestion { body["accessQuestion"] = accessQuestion }
        if let accessAnswer { body["accessAnswer"] = accessAnswer }
        if !selectedViewerIds.isEmpty { body["selectedViewerIds"] = selectedViewerIds.map(\.uuidString) }
        return try await authorizedAnyJSONRequest(
            path: "posts/\(postId.uuidString)/privacy",
            token: token,
            method: "PATCH",
            body: body,
            as: PostSummary.self
        )
    }

    func deletePost(token: String, postId: UUID) async throws {
        _ = try await authorizedRequest(
            path: "posts/\(postId.uuidString)",
            token: token,
            method: "DELETE",
            as: DeletedPostResult.self
        )
    }

    private func authRequest(path: String, body: [String: String]) async throws -> AuthResponse {
        var request = URLRequest(url: baseURL.appendingPathComponent(path))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(body)
        return try await self.request(request, as: AuthResponse.self)
    }

    private func authorizedRequest<T: Decodable>(
        path: String,
        token: String,
        method: String = "GET",
        as type: T.Type
    ) async throws -> T {
        var request = URLRequest(url: baseURL.appendingPathComponent(path))
        request.httpMethod = method
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        return try await self.request(request, as: type)
    }

    private func authorizedJSONRequest<T: Decodable>(
        path: String,
        token: String,
        body: [String: String],
        as type: T.Type
    ) async throws -> T {
        var request = URLRequest(url: baseURL.appendingPathComponent(path))
        request.httpMethod = "POST"
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(body)
        return try await self.request(request, as: type)
    }

    private func authorizedAnyJSONRequest<T: Decodable>(
        path: String,
        token: String,
        method: String,
        body: [String: Any],
        as type: T.Type
    ) async throws -> T {
        var request = URLRequest(url: baseURL.appendingPathComponent(path))
        request.httpMethod = method
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        return try await self.request(request, as: type)
    }

    private func request<T: Decodable>(_ url: URL, as type: T.Type) async throws -> T {
        try await request(
            URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData),
            as: type
        )
    }

    private func request<T: Decodable>(_ request: URLRequest, as type: T.Type) async throws -> T {
        var request = request
        request.cachePolicy = .reloadIgnoringLocalCacheData
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-HereMockAPI"), let data = mockData(for: request) {
            let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
            return try decode(data: data, response: response, as: type)
        }
        #endif
        let (data, response) = try await URLSession.shared.data(for: request)
        return try decode(data: data, response: response, as: type)
    }

    private func upload<T: Decodable>(
        _ request: URLRequest,
        body: Data,
        as type: T.Type,
        onProgress: (@MainActor (Double) -> Void)?
    ) async throws -> T {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-HereMockAPI"), let data = mockData(for: request) {
            await MainActor.run { onProgress?(0.35) }
            try? await Task.sleep(for: .milliseconds(120))
            await MainActor.run { onProgress?(0.82) }
            try? await Task.sleep(for: .milliseconds(120))
            await MainActor.run { onProgress?(1) }
            let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
            return try decode(data: data, response: response, as: type)
        }
        #endif
        var request = request
        request.cachePolicy = .reloadIgnoringLocalCacheData
        let payload = try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<APIHTTPPayload, Error>) in
            let task = URLSession.shared.uploadTask(with: request, from: body) { data, response, error in
                if let error {
                    continuation.resume(throwing: error)
                    return
                }
                guard let data, let response = response as? HTTPURLResponse else {
                    continuation.resume(throwing: APIError.invalidResponse)
                    return
                }
                continuation.resume(returning: APIHTTPPayload(data: data, statusCode: response.statusCode))
            }
            if let onProgress {
                Task {
                    while task.state == .suspended || task.state == .running {
                        let completed = task.progress.fractionCompleted
                        await MainActor.run { onProgress(max(0.02, min(0.96, completed))) }
                        try? await Task.sleep(for: .milliseconds(180))
                    }
                }
            }
            task.resume()
        }
        return try decode(data: payload.data, statusCode: payload.statusCode, as: type)
    }

    private nonisolated func decode<T: Decodable>(data: Data, response: URLResponse, as type: T.Type) throws -> T {
        guard let response = response as? HTTPURLResponse else {
            throw APIError.invalidResponse
        }
        return try decode(data: data, statusCode: response.statusCode, as: type)
    }

    private nonisolated func decode<T: Decodable>(data: Data, statusCode: Int, as type: T.Type) throws -> T {
        guard (200..<300).contains(statusCode) else {
            let message = (try? JSONDecoder().decode(ServerError.self, from: data).displayMessage)
                ?? "服务暂时不可用。"
            if statusCode == 401 {
                throw APIError.unauthorized(message)
            }
            throw APIError.server(message)
        }

        return try JSONDecoder().decode(type, from: data)
    }

#if DEBUG
    private nonisolated func mockData(for request: URLRequest) -> Data? {
        guard let url = request.url else { return nil }
        let path = url.path
        let method = request.httpMethod ?? "GET"
        let place = """
        {"id":"11111111-1111-1111-1111-111111111111","name":"广州市第十三中学（文德校区）","type":"school","province":"广东省","city":"广州市","district":"越秀区","address":"文德路","latitude":23.125,"longitude":113.270,"distanceMeters":120}
        """
        let media = """
        {"id":"44444444-4444-4444-4444-444444444444","mediaType":"image","originalUrl":null,"thumbnailUrl":null,"hlsUrl":null,"status":"ready"}
        """
        let post = """
        {"id":"22222222-2222-2222-2222-222222222222","title":null,"description":"初二1016班的此刻记忆","status":"published","visibility":"public","contentType":"school","locationVisibilityMode":"fuzzy","shotAt":"2026-06-29T10:00:00.000Z","publishedAt":"2026-06-29T10:05:00.000Z","createdAt":"2026-06-29T10:05:00.000Z","likeCount":128,"commentCount":16,"shareCount":9,"latitude":23.125,"longitude":113.270,"distanceMeters":120,"user":{"id":"33333333-3333-3333-3333-333333333333","nickname":"Here 测试员","avatarUrl":null},"place":{"id":"11111111-1111-1111-1111-111111111111","name":"广州市第十三中学（文德校区）","province":"广东省","city":"广州市","district":"越秀区"},"mediaAssets":[\(media)],"locked":false,"accessQuestion":null,"liked":false}
        """
        if path.hasSuffix("/posts") && method == "POST" { return Data(post.utf8) }
        if path.contains("/posts/") && path.hasSuffix("/privacy") { return Data(post.utf8) }
        if path.contains("/posts/") && method == "DELETE" { return Data(#"{"deleted":true}"#.utf8) }
        if path.hasSuffix("/posts/feed") || path.hasSuffix("/posts/nearby") || path.hasSuffix("/posts/following") || path.hasSuffix("/posts/mine") {
            return Data("{\"items\":[\(post)]}".utf8)
        }
        if path.hasSuffix("/posts/map-clusters") {
            let cluster = """
            {"gridId":"z8:1:1","latitude":23.125,"longitude":113.270,"count":3,"dominantPlace":{"id":"11111111-1111-1111-1111-111111111111","name":"广州市第十三中学（文德校区）","province":"广东省","city":"广州市","district":"越秀区"},"previewMedia":\(media),"previewPost":\(post)}
            """
            return Data("{\"items\":[\(cluster)]}".utf8)
        }
        if path.hasSuffix("/places/search") || path.hasSuffix("/places/nearby") {
            return Data("{\"items\":[\(place)]}".utf8)
        }
        if path.contains("/posts/place/") {
            if ProcessInfo.processInfo.environment["HERE_QA_EMPTY_PLACE"] == "1" {
                return Data("{\"place\":\(place),\"items\":[]}".utf8)
            }
            return Data("{\"place\":\(place),\"items\":[\(post)]}".utf8)
        }
        if path.contains("/places/") && path.hasSuffix("/timeline") {
            if ProcessInfo.processInfo.environment["HERE_QA_EMPTY_PLACE"] == "1" {
                let timeline = """
                {"place":\(place),"stats":{"postCount":0,"collectionCount":0,"hiddenCount":0},"collected":false,"relationships":{"favorite":false,"wantToGo":false,"visited":false,"visitedManually":false},"buckets":{"today":0,"week":0,"month":0,"year":0,"all":0,"years":[]},"latest":[],"hot":[],"mine":[],"publicHistory":[]}
                """
                return Data(timeline.utf8)
            }
            let timeline = """
            {"place":\(place),"stats":{"postCount":1,"collectionCount":2,"hiddenCount":1},"collected":false,"relationships":{"favorite":false,"wantToGo":true,"visited":true,"visitedManually":false},"buckets":{"today":1,"week":1,"month":1,"year":1,"all":1,"years":[{"year":2026,"count":1}]},"latest":[\(post)],"hot":[\(post)],"mine":[\(post)],"publicHistory":[\(post)]}
            """
            return Data(timeline.utf8)
        }
        if path.hasSuffix("/places/me/library") {
            return Data("{\"items\":[{\"place\":\(place),\"states\":{\"favorite\":true,\"wantToGo\":false,\"visited\":true},\"lastVisitedAt\":\"2026-06-29T10:00:00.000Z\",\"postCount\":1}],\"counts\":{\"visited\":1,\"favorites\":1,\"wantToGo\":0}}".utf8)
        }
        if path.hasSuffix("/places/me/memories") {
            return Data("{\"generatedAt\":\"2026-10-24T10:00:00.000Z\",\"onThisDay\":[\(post)],\"thisMonth\":[\(post)],\"years\":[{\"year\":2026,\"postCount\":1,\"placeCount\":1,\"cities\":[\"广州市\"],\"coverPost\":\(post)}]}".utf8)
        }
        if path.contains("/places/") && path.hasSuffix("/collection") { return Data(#"{"type":"favorite","active":true,"collected":true}"#.utf8) }
        if path.hasSuffix("/users/me/stats") { return Data(#"{"followers":9,"following":9,"mutuals":8,"likes":2337,"posts":35}"#.utf8) }
        if path.hasSuffix("/users/me/following") { return Data(#"{"items":[]}"#.utf8) }
        return nil
    }
#endif
}

private struct EventReference: Decodable { let id: UUID }
private struct APIHTTPPayload: Sendable { let data: Data; let statusCode: Int }
private struct ReportReference: Decodable { let id: UUID }
private struct BlockResult: Decodable { let blocked: Bool }
private struct DeletedResult: Decodable { let deleted: Bool }
private struct UpdatedResult: Decodable { let updated: Int }
private struct UnlockResult: Decodable { let unlocked: Bool }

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
