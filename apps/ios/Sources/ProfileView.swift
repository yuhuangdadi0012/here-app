import CoreLocation
import MapKit
import SwiftUI

struct ProfileView: View {
    @EnvironmentObject private var session: AppSession
    @StateObject private var locationManager = LocationManager()
    @State private var posts: [PostSummary] = []
    @State private var stats = ProfileStats.empty
    @State private var cameraPosition: MapCameraPosition = .region(Self.chinaRegion)
    @State private var visibleRegion = Self.chinaRegion
    @State private var selectedGroup: MemoryMapGroup?
    @State private var searchText = ""
    @State private var isSearching = false
    @State private var usesSatelliteMap = false
    @State private var isLoading = false
    @State private var errorMessage: String?
    @FocusState private var searchFieldIsFocused: Bool

    private static let chinaRegion = MKCoordinateRegion(
        center: CLLocationCoordinate2D(latitude: 35.8, longitude: 104.2),
        span: MKCoordinateSpan(latitudeDelta: 34, longitudeDelta: 48)
    )

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ProfileIdentityHeader(user: session.user, stats: stats)
                mapSection
            }
            .background(Color(red: 0.95, green: 0.94, blue: 0.89))
            .navigationTitle("我")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { profileMenu }
            .task { await loadProfile() }
            .onChange(of: locationManager.location) { _, location in
                guard let coordinate = location?.coordinate else { return }
                withAnimation(.easeInOut(duration: 0.55)) {
                    cameraPosition = .region(
                        MKCoordinateRegion(
                            center: coordinate,
                            span: MKCoordinateSpan(latitudeDelta: 0.08, longitudeDelta: 0.08)
                        )
                    )
                }
            }
            .sheet(item: $selectedGroup) { group in
                MemoryGroupSheet(group: group)
            }
        }
    }

    private var mapSection: some View {
        ZStack {
            styledMap

            if isLoading && posts.isEmpty {
                VStack(spacing: 12) {
                    ProgressView()
                        .controlSize(.large)
                    Text("正在展开你的足迹…")
                        .font(.subheadline)
                }
                .padding(22)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            }
        }
        .overlay(alignment: .topLeading) { footprintBadge }
        .overlay(alignment: .topTrailing) { mapControls }
        .overlay(alignment: .bottomTrailing) { searchButton }
        .overlay(alignment: .bottom) {
            if isSearching { searchPanel }
        }
        .overlay(alignment: .top) {
            if let errorMessage {
                Label(errorMessage, systemImage: "wifi.exclamationmark")
                    .font(.caption)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(.ultraThinMaterial, in: Capsule())
                    .padding(.top, 10)
            }
        }
        .clipped()
    }

    @ViewBuilder
    private var styledMap: some View {
        if usesSatelliteMap {
            memoryMap.mapStyle(.hybrid(elevation: .realistic))
        } else {
            memoryMap.mapStyle(.standard(elevation: .realistic))
        }
    }

    private var memoryMap: some View {
        Map(position: $cameraPosition, interactionModes: .all) {
            UserAnnotation()
            ForEach(mapClusters) { cluster in
                Annotation(cluster.title, coordinate: cluster.coordinate, anchor: .bottom) {
                    MapPhotoMarker(cluster: cluster) {
                        if cluster.groups.count == 1, let group = cluster.groups.first {
                            selectedGroup = group
                        } else {
                            focus(on: cluster)
                        }
                    }
                }
            }
        }
        .onMapCameraChange(frequency: .onEnd) { context in
            visibleRegion = context.region
        }
        .mapControls {
            MapCompass()
            MapScaleView()
        }
    }

    private var footprintBadge: some View {
        Label("\(memoryGroups.count) 个地点", systemImage: "mappin.and.ellipse")
            .font(.caption.bold())
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(.ultraThinMaterial, in: Capsule())
            .padding(12)
    }

    private var mapControls: some View {
        VStack(spacing: 0) {
            Button {
                usesSatelliteMap.toggle()
            } label: {
                Image(systemName: usesSatelliteMap ? "map.fill" : "square.3.layers.3d")
            }
            .accessibilityLabel(usesSatelliteMap ? "切换标准地图" : "切换卫星地图")

            Divider().padding(.horizontal, 9)

            Button {
                locationManager.requestLocation()
            } label: {
                Image(systemName: "location.fill")
            }
            .accessibilityLabel("定位到当前位置")

            Divider().padding(.horizontal, 9)

            Button {
                fitAllMemories()
            } label: {
                Image(systemName: "globe.asia.australia.fill")
            }
            .accessibilityLabel("查看全部足迹")
        }
        .font(.title3)
        .foregroundStyle(.primary)
        .frame(width: 48)
        .background(.ultraThinMaterial, in: Capsule())
        .padding(12)
    }

    private var searchButton: some View {
        Button {
            withAnimation(.snappy) {
                isSearching = true
                searchFieldIsFocused = true
            }
        } label: {
            Image(systemName: "magnifyingglass")
                .font(.title2.bold())
                .frame(width: 54, height: 54)
                .background(.ultraThinMaterial, in: Circle())
        }
        .foregroundStyle(.primary)
        .accessibilityLabel("搜索我的足迹")
        .padding(14)
        .opacity(isSearching ? 0 : 1)
    }

    private var searchPanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                TextField("搜索省份、城市或地点", text: $searchText)
                    .focused($searchFieldIsFocused)
                    .textInputAutocapitalization(.never)
                    .onSubmit { focusFirstSearchResult() }
                Button {
                    withAnimation(.snappy) {
                        searchText = ""
                        isSearching = false
                        searchFieldIsFocused = false
                    }
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
                .accessibilityLabel("关闭搜索")
            }

            if !searchText.isEmpty {
                if searchResults.isEmpty {
                    Text("没有找到这个足迹")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(searchResults.prefix(8)) { group in
                                Button {
                                    focus(on: group)
                                } label: {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(group.placeName)
                                            .font(.subheadline.bold())
                                        Text(group.locationLine)
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                    }
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 8)
                                    .background(Color.white.opacity(0.7), in: Capsule())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
            }
        }
        .padding(14)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .padding(12)
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }

    @ToolbarContentBuilder
    private var profileMenu: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            Menu {
                Button {
                    Task { await loadProfile() }
                } label: {
                    Label("刷新资料", systemImage: "arrow.clockwise")
                }
                Button(role: .destructive) {
                    session.logout()
                } label: {
                    Label("退出登录", systemImage: "rectangle.portrait.and.arrow.right")
                }
            } label: {
                Image(systemName: "line.3.horizontal")
            }
        }
    }

    private var memoryGroups: [MemoryMapGroup] {
        let mappablePosts = posts.filter { $0.latitude != nil && $0.longitude != nil }
        let grouped = Dictionary(grouping: mappablePosts) { post in
            post.place?.id.uuidString ?? post.id.uuidString
        }
        return grouped.values.compactMap(MemoryMapGroup.init(posts:)).sorted {
            $0.placeName.localizedCompare($1.placeName) == .orderedAscending
        }
    }

    private var searchResults: [MemoryMapGroup] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return [] }
        return memoryGroups.filter { group in
            group.searchableText.localizedCaseInsensitiveContains(query)
        }
    }

    private var mapClusters: [MemoryMapCluster] {
        let longitudeCell = max(0.12, visibleRegion.span.longitudeDelta / 5)
        let latitudeCell = max(0.1, visibleRegion.span.latitudeDelta / 7)
        let grouped = Dictionary(grouping: memoryGroups) { group in
            let column = Int(floor(group.coordinate.longitude / longitudeCell))
            let row = Int(floor(group.coordinate.latitude / latitudeCell))
            return "\(row):\(column)"
        }
        return grouped.map { key, groups in
            MemoryMapCluster(id: key, groups: groups)
        }
    }

    @MainActor
    private func loadProfile() async {
        guard let token = session.accessToken else { return }
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        do {
            async let loadedPosts = APIClient.shared.myPosts(token: token)
            async let loadedStats = APIClient.shared.profileStats(token: token)
            let (newPosts, newStats) = try await (loadedPosts, loadedStats)
            posts = newPosts
            stats = newStats
            fitAllMemories()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func fitAllMemories() {
        let groups = memoryGroups
        guard !groups.isEmpty else {
            cameraPosition = .region(Self.chinaRegion)
            return
        }

        let latitudes = groups.map(\.coordinate.latitude)
        let longitudes = groups.map(\.coordinate.longitude)
        let latitudeRange = (latitudes.max() ?? 0) - (latitudes.min() ?? 0)
        let longitudeRange = (longitudes.max() ?? 0) - (longitudes.min() ?? 0)
        let region = MKCoordinateRegion(
            center: CLLocationCoordinate2D(
                latitude: ((latitudes.max() ?? 0) + (latitudes.min() ?? 0)) / 2,
                longitude: ((longitudes.max() ?? 0) + (longitudes.min() ?? 0)) / 2
            ),
            span: MKCoordinateSpan(
                latitudeDelta: min(160, max(0.12, latitudeRange * 1.55)),
                longitudeDelta: min(340, max(0.12, longitudeRange * 1.35))
            )
        )
        withAnimation(.easeInOut(duration: 0.6)) {
            cameraPosition = .region(region)
            visibleRegion = region
        }
    }

    private func focus(on group: MemoryMapGroup) {
        withAnimation(.easeInOut(duration: 0.55)) {
            cameraPosition = .region(
                MKCoordinateRegion(
                    center: group.coordinate,
                    span: MKCoordinateSpan(latitudeDelta: 0.6, longitudeDelta: 0.6)
                )
            )
            searchText = ""
            isSearching = false
            searchFieldIsFocused = false
        }
    }

    private func focus(on cluster: MemoryMapCluster) {
        let latitudes = cluster.groups.map(\.coordinate.latitude)
        let longitudes = cluster.groups.map(\.coordinate.longitude)
        let latitudeRange = (latitudes.max() ?? 0) - (latitudes.min() ?? 0)
        let longitudeRange = (longitudes.max() ?? 0) - (longitudes.min() ?? 0)
        let region = MKCoordinateRegion(
            center: cluster.coordinate,
            span: MKCoordinateSpan(
                latitudeDelta: max(0.8, latitudeRange * 1.8),
                longitudeDelta: max(0.8, longitudeRange * 1.8)
            )
        )
        withAnimation(.easeInOut(duration: 0.55)) {
            cameraPosition = .region(region)
            visibleRegion = region
        }
    }

    private func focusFirstSearchResult() {
        guard let first = searchResults.first else { return }
        focus(on: first)
    }
}

private struct ProfileIdentityHeader: View {
    let user: UserProfile?
    let stats: ProfileStats

    var body: some View {
        VStack(spacing: 16) {
            HStack(spacing: 15) {
                Circle()
                    .fill(
                        LinearGradient(
                            colors: [.teal, Color(red: 0.94, green: 0.48, blue: 0.22)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 72, height: 72)
                    .overlay {
                        Text(String(user?.nickname.prefix(1) ?? "H"))
                            .font(.title.bold())
                            .foregroundStyle(.white)
                    }

                VStack(alignment: .leading, spacing: 4) {
                    Text(user?.nickname ?? "Here 用户")
                        .font(.title2.bold())
                    Text("Here ID · \(user?.id.uuidString.prefix(8).lowercased() ?? "new-user")")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(user?.bio?.isEmpty == false ? user?.bio ?? "" : "把去过的地方，慢慢留成一张地图。")
                        .font(.subheadline)
                        .lineLimit(2)
                }
                Spacer(minLength: 0)
            }

            HStack(spacing: 0) {
                ProfileStat(value: stats.followers, label: "粉丝")
                ProfileStat(value: stats.following, label: "关注")
                ProfileStat(value: stats.mutuals, label: "互关")
                ProfileStat(value: stats.likes, label: "获赞")
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .padding(.bottom, 14)
        .background(Color(red: 0.95, green: 0.94, blue: 0.89))
    }
}

private struct ProfileStat: View {
    let value: Int
    let label: String

    var body: some View {
        VStack(spacing: 2) {
            Text(value.compactCount)
                .font(.headline)
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}

private struct MemoryMapGroup: Identifiable {
    let id: String
    let posts: [PostSummary]
    let coordinate: CLLocationCoordinate2D
    let placeName: String
    let locationLine: String
    let searchableText: String

    init?(posts: [PostSummary]) {
        guard let first = posts.first,
              let latitude = first.latitude?.value,
              let longitude = first.longitude?.value else { return nil }
        let place = first.place
        self.id = place?.id.uuidString ?? first.id.uuidString
        self.posts = posts.sorted { $0.createdAt > $1.createdAt }
        coordinate = CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
        placeName = place?.name ?? "回忆地点"
        locationLine = [place?.province, place?.city, place?.district]
            .compactMap { $0 }
            .filter { !$0.isEmpty }
            .reduce(into: [String]()) { result, item in
                if !result.contains(item) { result.append(item) }
            }
            .joined(separator: " · ")
        searchableText = ([placeName, locationLine] + posts.compactMap { $0.description }).joined(separator: " ")
    }

    var previewURL: URL? {
        let media = posts.first?.mediaAssets.first
        return APIClient.mediaURL(for: media?.thumbnailUrl ?? media?.originalUrl)
    }

    var containsVideo: Bool {
        posts.contains { $0.mediaAssets.contains { $0.mediaType == "video" } }
    }
}

private struct MemoryMapCluster: Identifiable {
    let id: String
    let groups: [MemoryMapGroup]
    let coordinate: CLLocationCoordinate2D

    init(id: String, groups: [MemoryMapGroup]) {
        self.id = id
        self.groups = groups
        coordinate = CLLocationCoordinate2D(
            latitude: groups.map(\.coordinate.latitude).reduce(0, +) / Double(groups.count),
            longitude: groups.map(\.coordinate.longitude).reduce(0, +) / Double(groups.count)
        )
    }

    var title: String {
        groups.count == 1 ? groups[0].placeName : "\(groups.count) 个地点"
    }

    var postCount: Int {
        groups.reduce(0) { $0 + $1.posts.count }
    }

    var previewURL: URL? {
        groups.first?.previewURL
    }

    var containsVideo: Bool {
        groups.contains(where: \.containsVideo)
    }
}

private struct MapPhotoMarker: View {
    let cluster: MemoryMapCluster
    let action: () -> Void

    private var markerSize: CGSize {
        cluster.groups.count > 1 ? CGSize(width: 58, height: 66) : CGSize(width: 46, height: 54)
    }

    var body: some View {
        Button(action: action) {
            ZStack(alignment: .bottomLeading) {
                AsyncImage(url: cluster.previewURL) { phase in
                    if let image = phase.image {
                        image.resizable().scaledToFill()
                    } else {
                        LinearGradient(colors: [.teal.opacity(0.8), .orange.opacity(0.75)], startPoint: .top, endPoint: .bottom)
                            .overlay { Image(systemName: "photo").foregroundStyle(.white) }
                    }
                }
                .frame(width: markerSize.width, height: markerSize.height)
                .clipped()

                LinearGradient(colors: [.clear, .black.opacity(0.62)], startPoint: .center, endPoint: .bottom)

                HStack(spacing: 3) {
                    if cluster.containsVideo { Image(systemName: "play.fill") }
                    Text("\(cluster.postCount)")
                }
                .font(.caption2.bold())
                .foregroundStyle(.white)
                .padding(5)
            }
            .frame(width: markerSize.width, height: markerSize.height)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(.white, lineWidth: 3)
            }
            .shadow(color: .black.opacity(0.28), radius: 5, y: 3)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(cluster.title)，\(cluster.postCount) 条内容")
    }
}

private struct MemoryGroupSheet: View {
    @Environment(\.dismiss) private var dismiss
    let group: MemoryMapGroup

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    TabView {
                        ForEach(group.posts) { post in
                            AsyncImage(url: post.mediaAssets.first?.displayURL) { phase in
                                if let image = phase.image {
                                    image.resizable().scaledToFill()
                                } else {
                                    Color.teal.opacity(0.14)
                                        .overlay { ProgressView() }
                                }
                            }
                            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                            .padding(.horizontal, 16)
                        }
                    }
                    .frame(height: 330)
                    .tabViewStyle(.page(indexDisplayMode: group.posts.count > 1 ? .always : .never))

                    VStack(alignment: .leading, spacing: 10) {
                        Label(group.placeName, systemImage: "mappin.and.ellipse")
                            .font(.title2.bold())
                        if !group.locationLine.isEmpty {
                            Text(group.locationLine)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                        Text("这里留下了 \(group.posts.count) 段内容")
                            .font(.headline)

                        ForEach(group.posts) { post in
                            VStack(alignment: .leading, spacing: 5) {
                                Text(post.description ?? post.title ?? "一段留在这里的回忆")
                                Label(post.statusLabel, systemImage: post.statusIcon)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 24)
                }
            }
            .navigationTitle("地点内容")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

private extension PostMedia {
    var displayURL: URL? {
        APIClient.mediaURL(for: thumbnailUrl ?? originalUrl)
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

private extension Int {
    var compactCount: String {
        if self >= 10_000 {
            return String(format: "%.1f万", Double(self) / 10_000)
                .replacingOccurrences(of: ".0", with: "")
        }
        return "\(self)"
    }
}
