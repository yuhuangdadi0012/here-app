import Foundation

struct UserProfile: Codable, Identifiable, Hashable {
    let id: UUID
    let hereId: String?
    let email: String?
    let phone: String?
    let nickname: String
    let avatarUrl: String?
    let bio: String?
    let city: String?
    let gender: String?
    let birthday: String?
    let interests: [String]?
    let defaultPrivacy: String?
    let allowNearbyDiscovery: Bool?
    let preciseLocationWarning: Bool?
    let messagePrivacy: String?
    let memoryReminders: Bool?
}

struct AuthResponse: Decodable {
    let accessToken: String
    let user: UserProfile
}

@MainActor
final class AppSession: ObservableObject {
    @Published private(set) var user: UserProfile?
    @Published private(set) var accessToken: String?
    @Published private(set) var isBusy = false
    let recommendationSessionId = UUID()

    private let tokenAccount = "access-token"
    private let profileKey = "here.session.profile"

    init() {
        accessToken = KeychainStore.read(account: tokenAccount)
        if let data = UserDefaults.standard.data(forKey: profileKey) {
            user = try? JSONDecoder().decode(UserProfile.self, from: data)
        }
#if DEBUG
        let environment = ProcessInfo.processInfo.environment
        let arguments = ProcessInfo.processInfo.arguments
        func argument(after key: String) -> String? {
            guard let index = arguments.firstIndex(of: key), arguments.indices.contains(index + 1) else { return nil }
            return arguments[index + 1]
        }
        if accessToken == nil,
           let email = environment["HERE_QA_EMAIL"] ?? argument(after: "-HereQAEmail"),
           let password = environment["HERE_QA_PASSWORD"] ?? argument(after: "-HereQAPassword") {
            Task { try? await login(email: email, password: password) }
        }
        if arguments.contains("-HereUITestAuthenticated") {
            accessToken = "ui-test-token"
            user = UserProfile(
                id: UUID(uuidString: "33333333-3333-3333-3333-333333333333")!,
                hereId: "8a062498",
                email: "ui-test@here.local",
                phone: nil,
                nickname: "Here 测试员",
                avatarUrl: nil,
                bio: "把去过的地方，慢慢留成一张地图。",
                city: "上海",
                gender: nil,
                birthday: nil,
                interests: ["旅行", "学校", "此刻"],
                defaultPrivacy: "private",
                allowNearbyDiscovery: true,
                preciseLocationWarning: true,
                messagePrivacy: "following",
                memoryReminders: true
            )
        }
#endif
    }

    var isAuthenticated: Bool { accessToken != nil }

    func login(email: String, password: String) async throws {
        try await authenticate {
            try await APIClient.shared.login(email: email, password: password)
        }
    }

    func register(email: String, nickname: String, password: String) async throws {
        try await authenticate {
            try await APIClient.shared.register(email: email, nickname: nickname, password: password)
        }
    }

    func logout() {
        KeychainStore.delete(account: tokenAccount)
        UserDefaults.standard.removeObject(forKey: profileKey)
        accessToken = nil
        user = nil
    }

    @discardableResult
    func logoutIfUnauthorized(_ error: Error) -> Bool {
        if case APIError.unauthorized = error {
            logout()
            return true
        }
        return false
    }

    func applyProfile(_ profile: UserProfile) {
        user = profile
        if let data = try? JSONEncoder().encode(profile) {
            UserDefaults.standard.set(data, forKey: profileKey)
        }
    }

    private func authenticate(_ operation: () async throws -> AuthResponse) async throws {
        isBusy = true
        defer { isBusy = false }
        let response = try await operation()
        try KeychainStore.save(response.accessToken, account: tokenAccount)
        if let data = try? JSONEncoder().encode(response.user) {
            UserDefaults.standard.set(data, forKey: profileKey)
        }
        accessToken = response.accessToken
        user = response.user
    }
}
