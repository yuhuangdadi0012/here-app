import MapKit
import SwiftUI

struct ProfileView: View {
    @EnvironmentObject private var session: AppSession
    @State private var posts: [PostSummary] = []
    @State private var isLoading = false
    @State private var errorMessage: String?

    private let gridColumns = [
        GridItem(.flexible(), spacing: 8),
        GridItem(.flexible(), spacing: 8),
        GridItem(.flexible(), spacing: 8)
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 24) {
                    profileHeader
                    statistics

                    VStack(alignment: .leading, spacing: 10) {
                        Text("人生地图")
                            .font(.title2.bold())
                        Text("只展示内容地点，不展示你的实时位置或连续轨迹。")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                        LifeMap(posts: posts)
                    }

                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Text("我的回忆")
                                .font(.title2.bold())
                            Spacer()
                            if isLoading { ProgressView() }
                        }
                        memories
                    }

                    Button(role: .destructive) {
                        session.logout()
                    } label: {
                        Label("退出登录", systemImage: "rectangle.portrait.and.arrow.right")
                    }
                    .buttonStyle(.bordered)
                }
                .padding(20)
            }
            .background(Color(red: 0.95, green: 0.94, blue: 0.89))
            .navigationTitle("我的 Here")
            .refreshable { await loadPosts() }
            .task { await loadPosts() }
        }
    }

    private var profileHeader: some View {
        HStack(spacing: 16) {
            Circle()
                .fill(
                    LinearGradient(
                        colors: [.teal, Color(red: 0.95, green: 0.50, blue: 0.24)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .frame(width: 76, height: 76)
                .overlay {
                    Text(String(session.user?.nickname.prefix(1) ?? "H"))
                        .font(.title.bold())
                        .foregroundStyle(.white)
                }
            VStack(alignment: .leading, spacing: 4) {
                Text(session.user?.nickname ?? "Here 用户")
                    .font(.title.bold())
                Text(session.user?.email ?? "")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                Text("你的地点，你的边界。")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.teal)
            }
        }
    }

    private var statistics: some View {
        HStack(spacing: 10) {
            StatCard(value: posts.count, label: "回忆")
            StatCard(value: uniquePlaceCount, label: "地点")
            StatCard(value: uniqueCityCount, label: "城市")
        }
    }

    @ViewBuilder
    private var memories: some View {
        if isLoading && posts.isEmpty {
            HStack(spacing: 10) {
                ProgressView()
                Text("正在整理你留在地图上的回忆…")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, minHeight: 180)
        } else if let errorMessage, posts.isEmpty {
            ContentUnavailableView {
                Label("暂时读取不到回忆", systemImage: "wifi.exclamationmark")
            } description: {
                Text(errorMessage)
            } actions: {
                Button("重新加载") { Task { await loadPosts() } }
            }
            .frame(minHeight: 240)
        } else if posts.isEmpty && !isLoading {
            ContentUnavailableView(
                "从第一段回忆开始",
                systemImage: "photo.on.rectangle.angled",
                description: Text("发布照片并选择地点后，它会出现在人生地图里。")
            )
            .frame(minHeight: 240)
        } else {
            LazyVGrid(columns: gridColumns, spacing: 8) {
                ForEach(posts) { post in
                    MemoryTile(post: post)
                }
            }
        }
    }

    private var uniquePlaceCount: Int {
        Set(posts.compactMap { $0.place?.id }).count
    }

    private var uniqueCityCount: Int {
        Set(posts.compactMap { $0.place?.city }).count
    }

    @MainActor
    private func loadPosts() async {
        guard let token = session.accessToken else { return }
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        do {
            posts = try await APIClient.shared.myPosts(token: token)
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

private struct StatCard: View {
    let value: Int
    let label: String

    var body: some View {
        VStack(spacing: 3) {
            Text("\(value)")
                .font(.title2.bold())
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 14)
        .background(.white.opacity(0.72), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}

private struct LifeMap: View {
    let posts: [PostSummary]

    private var mappedPosts: [PostSummary] {
        posts.filter { $0.latitude != nil && $0.longitude != nil }
    }

    private var region: MKCoordinateRegion {
        guard !mappedPosts.isEmpty else {
            return MKCoordinateRegion(
                center: CLLocationCoordinate2D(latitude: 35.8, longitude: 104.2),
                span: MKCoordinateSpan(latitudeDelta: 35, longitudeDelta: 35)
            )
        }

        let latitudes = mappedPosts.compactMap { $0.latitude?.value }
        let longitudes = mappedPosts.compactMap { $0.longitude?.value }
        let latitudeRange = (latitudes.max() ?? 0) - (latitudes.min() ?? 0)
        let longitudeRange = (longitudes.max() ?? 0) - (longitudes.min() ?? 0)
        return MKCoordinateRegion(
            center: CLLocationCoordinate2D(
                latitude: latitudes.reduce(0, +) / Double(latitudes.count),
                longitude: longitudes.reduce(0, +) / Double(longitudes.count)
            ),
            span: MKCoordinateSpan(
                latitudeDelta: max(latitudeRange * 1.8, 0.08),
                longitudeDelta: max(longitudeRange * 1.8, 0.08)
            )
        )
    }

    var body: some View {
        Map(initialPosition: .region(region), interactionModes: []) {
            ForEach(mappedPosts) { post in
                if let latitude = post.latitude?.value,
                   let longitude = post.longitude?.value {
                    Marker(
                        post.place?.name ?? "回忆地点",
                        coordinate: CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
                    )
                    .tint(post.visibility == "private" ? .orange : .teal)
                }
            }
        }
        .id(mappedPosts.map(\.id))
        .mapStyle(.standard(elevation: .realistic))
        .frame(height: 230)
        .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        .overlay {
            if mappedPosts.isEmpty {
                Text("发布第一段带地点的回忆后，地图会在这里亮起。")
                    .font(.footnote)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)
                    .padding(28)
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            }
        }
    }
}

private struct MemoryTile: View {
    let post: PostSummary

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            AsyncImage(url: APIClient.mediaURL(for: post.mediaAssets.first?.originalUrl)) { phase in
                if let image = phase.image {
                    image.resizable().scaledToFill()
                } else {
                    Color.teal.opacity(0.14)
                        .overlay { Image(systemName: "photo").foregroundStyle(.secondary) }
                }
            }
            .frame(maxWidth: .infinity)
            .aspectRatio(0.82, contentMode: .fit)
            .clipped()

            LinearGradient(colors: [.clear, .black.opacity(0.58)], startPoint: .center, endPoint: .bottom)

            Label(post.statusLabel, systemImage: post.statusIcon)
                .font(.caption2.bold())
                .foregroundStyle(.white)
                .padding(7)
        }
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .accessibilityLabel("\(post.place?.name ?? "回忆")，\(post.statusLabel)")
    }
}

private extension PostSummary {
    var statusLabel: String {
        if visibility == "private" { return "仅自己" }
        switch status {
        case "pending_review": return "审核中"
        case "published": return "已公开"
        case "rejected": return "未通过"
        default: return "未发布"
        }
    }

    var statusIcon: String {
        if visibility == "private" { return "lock.fill" }
        switch status {
        case "pending_review": return "clock.fill"
        case "published": return "globe.asia.australia.fill"
        case "rejected": return "exclamationmark.triangle.fill"
        default: return "eye.slash.fill"
        }
    }
}
