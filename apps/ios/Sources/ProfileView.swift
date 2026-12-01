import CoreLocation
import MapKit
import PhotosUI
import SwiftUI
import UIKit

struct ProfileView: View {
    @EnvironmentObject private var session: AppSession
    @EnvironmentObject private var events: AppEventCenter
    @StateObject private var locationManager = LocationManager()
    @State private var posts: [PostSummary] = []
    @State private var stats = ProfileStats.empty
    @State private var memoryDigest: MemoryDigest?
    @State private var cameraPosition: MapCameraPosition = .region(Self.chinaRegion)
    @State private var visibleRegion = Self.chinaRegion
    @State private var mapFitID = UUID()
    @State private var selectedGroup: MemoryMapGroup?
    @State private var selectedStory: TravelStory?
    @State private var selectedPost: PostSummary?
    @State private var showsGlobe = true
    @State private var searchText = ""
    @State private var isSearching = false
    @State private var usesSatelliteMap = false
    @State private var isLoading = false
    @State private var errorMessage: String?
    @State private var selectedSocialKind: SocialKind?
    @State private var showsSettings = false
    @State private var showsPeopleDiscovery = false
    @State private var showsVisitors = false
    @State private var showsMemories = false
    @State private var showsEditProfile = false
    @State private var shouldFocusOnCurrentLocation = false
    @FocusState private var searchFieldIsFocused: Bool

    private static let chinaRegion = MKCoordinateRegion(
        center: CLLocationCoordinate2D(latitude: 35.8, longitude: 104.2),
        span: MKCoordinateSpan(latitudeDelta: 34, longitudeDelta: 48)
    )

    var body: some View {
        NavigationStack {
            ZStack(alignment: .top) {
                mapSection
                    .ignoresSafeArea()
                VStack(spacing: 8) {
                    ProfileTopActions(
                        onAddFriend: { showsPeopleDiscovery = true },
                        onVisitors: { showsVisitors = true },
                        memoryCount: memoryDigest?.itemCount ?? 0,
                        onMemories: { showsMemories = true },
                        onSearch: {
                            withAnimation(.snappy) {
                                showsGlobe = false
                                isSearching = true
                                searchFieldIsFocused = true
                            }
                        },
                        onSettings: { showsSettings = true }
                    )
                    ProfileIdentityHeader(user: session.user, stats: stats, onEdit: { showsEditProfile = true }) {
                        selectedSocialKind = $0
                    }
                }
                .padding(.horizontal, 12)
            }
            .toolbar(.hidden, for: .navigationBar)
            .task(id: session.accessToken) { await loadProfile() }
            .onChange(of: events.contentRevision) { _, _ in Task { await loadProfile() } }
            .onAppear {
                if !posts.isEmpty {
                    fitAllMemories()
                }
            }
            .onChange(of: posts.count) { _, count in
                guard count > 0 else { return }
                DispatchQueue.main.async {
                    fitAllMemories()
                }
            }
            .onChange(of: locationManager.location) { _, location in
                guard shouldFocusOnCurrentLocation, let coordinate = location?.coordinate else { return }
                shouldFocusOnCurrentLocation = false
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
                MemoryGroupSheet(group: group, onOpenPost: { post in
                    selectedGroup = nil
                    selectedPost = post
                })
            }
            .sheet(item: $selectedStory) { story in
                TravelStorySheet(story: story) { post in
                    selectedStory = nil
                    selectedPost = post
                }
            }
            .fullScreenCover(item: $selectedPost) { post in
                PostDetailView(post: post)
                    .environmentObject(session)
            }
            .sheet(item: $selectedSocialKind) { kind in
                SocialListSheet(kind: kind)
                    .environmentObject(session)
            }
            .sheet(isPresented: $showsSettings) {
                SettingsView()
                    .environmentObject(session)
            }
            .sheet(isPresented: $showsPeopleDiscovery) {
                PeopleDiscoverySheet()
                    .environmentObject(session)
            }
            .sheet(isPresented: $showsVisitors) {
                VisitorPrivacySheet()
            }
            .sheet(isPresented: $showsMemories) {
                MemoryDigestSheet(digest: memoryDigest) { post in
                    showsMemories = false
                    selectedPost = post
                }
            }
            .sheet(isPresented: $showsEditProfile) {
                EditProfileSheet().environmentObject(session)
            }
        }
    }

    private var mapSection: some View {
        ZStack {
            if showsGlobe {
                ProfileGlobeView(groups: memoryGroups) { group in
                    selectedGroup = group
                } onCluster: { cluster in
                    showsGlobe = false
                    focus(on: cluster)
                }
            } else {
                styledMap
            }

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
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if !isSearching && !travelStories.isEmpty {
                TravelStoryRail(stories: travelStories) { story in
                    showsGlobe = false
                    selectedStory = story
                    focus(on: story)
                }
                .padding(.bottom, 84)
            }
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
            memoryMap.mapStyle(.hybrid(elevation: .flat))
        } else {
            memoryMap.mapStyle(.standard(elevation: .realistic))
        }
    }

    private var memoryMap: some View {
        Map(position: $cameraPosition, interactionModes: .all) {
            UserAnnotation()
            if let selectedStory {
                MapPolyline(coordinates: selectedStory.coordinates)
                    .stroke(.teal.opacity(0.82), style: StrokeStyle(lineWidth: 2.4, lineCap: .round, lineJoin: .round))
                ForEach(Array(selectedStory.posts.enumerated()), id: \.element.id) { index, post in
                    if let coordinate = post.coordinate {
                        Annotation("第 \(index + 1) 站", coordinate: coordinate, anchor: .center) {
                            Button { selectedPost = post } label: {
                                StoryStepMarker(index: index + 1, post: post)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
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
        .id(mapFitID)
    }

    private var footprintBadge: some View {
        Label("\(memoryGroups.count) 个地点", systemImage: "mappin.and.ellipse")
        .font(.caption.bold())
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(.ultraThinMaterial, in: Capsule())
            .padding(.top, 268)
            .padding(.leading, 12)
    }

    private var mapControls: some View {
        VStack(spacing: 0) {
            Button {
                if showsGlobe {
                    showsGlobe = false
                    fitAllMemories()
                } else {
                    withAnimation(.easeInOut(duration: 0.35)) {
                        usesSatelliteMap.toggle()
                    }
                    fitAllMemories()
                }
            } label: {
                Image(systemName: showsGlobe ? "map.fill" : (usesSatelliteMap ? "map.fill" : "square.3.layers.3d"))
            }
            .accessibilityLabel(showsGlobe ? "切换平面地图" : (usesSatelliteMap ? "切换标准地图" : "切换卫星地图"))

            Divider().padding(.horizontal, 9)

            Button {
                showsGlobe = false
                shouldFocusOnCurrentLocation = true
                locationManager.requestLocation()
                if let coordinate = locationManager.location?.coordinate {
                    shouldFocusOnCurrentLocation = false
                    withAnimation(.easeInOut(duration: 0.55)) {
                        cameraPosition = .region(
                            MKCoordinateRegion(
                                center: coordinate,
                                span: MKCoordinateSpan(latitudeDelta: 0.08, longitudeDelta: 0.08)
                            )
                        )
                    }
                }
            } label: {
                Image(systemName: "location.fill")
            }
            .accessibilityLabel("定位到当前位置")

            Divider().padding(.horizontal, 9)

            Button {
                selectedStory = nil
                showsGlobe = true
            } label: {
                Image(systemName: "globe.asia.australia.fill")
            }
            .accessibilityLabel("查看地球足迹")
        }
        .font(.title3)
        .foregroundStyle(.primary)
        .frame(width: 48)
        .background(.ultraThinMaterial, in: Capsule())
        .padding(.top, 268)
        .padding(.trailing, 12)
    }

    private var searchButton: some View {
        Button {
            withAnimation(.snappy) {
                showsGlobe = false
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
        let longitudeCell = max(0.28, visibleRegion.span.longitudeDelta / 3.2)
        let latitudeCell = max(0.24, visibleRegion.span.latitudeDelta / 4.2)
        let grouped = Dictionary(grouping: memoryGroups) { group in
            let column = Int(floor(group.coordinate.longitude / longitudeCell))
            let row = Int(floor(group.coordinate.latitude / latitudeCell))
            return "\(row):\(column)"
        }
        return grouped.map { key, groups in
            MemoryMapCluster(id: key, groups: groups)
        }
    }

    private var travelStories: [TravelStory] {
        TravelStory.makeStories(from: posts)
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
            async let loadedUser = APIClient.shared.me(token: token)
            let (newPosts, newStats, newUser) = try await (loadedPosts, loadedStats, loadedUser)
            posts = newPosts
            stats = newStats
            session.applyProfile(newUser)
            memoryDigest = try? await APIClient.shared.memoryDigest(token: token)
            DispatchQueue.main.async {
                fitAllMemories()
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func fitAllMemories(includeOutliers: Bool = false) {
        let allGroups = memoryGroups
        let groups = includeOutliers ? allGroups : densestLongitudeGroups(from: allGroups)
        guard !groups.isEmpty else {
            cameraPosition = .region(Self.chinaRegion)
            return
        }

        let latitudes = groups.map(\.coordinate.latitude)
        let longitudes = groups.map(\.coordinate.longitude)
        let latitudeRange = (latitudes.max() ?? 0) - (latitudes.min() ?? 0)
        var longitudeFit = shortestLongitudeFit(for: longitudes)
        let latitudeSpan = min(150, max(0.4, latitudeRange * 1.75))
        longitudeFit.span = min(330, max(0.4, longitudeFit.span * 1.22))
        let region = MKCoordinateRegion(
            center: CLLocationCoordinate2D(
                latitude: ((latitudes.max() ?? 0) + (latitudes.min() ?? 0)) / 2 + latitudeSpan * 0.18,
                longitude: longitudeFit.center
            ),
            span: MKCoordinateSpan(latitudeDelta: latitudeSpan, longitudeDelta: longitudeFit.span)
        )
        withAnimation(.easeInOut(duration: 0.6)) {
            cameraPosition = .region(region)
            visibleRegion = region
            mapFitID = UUID()
        }
    }

    private func shortestLongitudeFit(for longitudes: [Double]) -> (center: Double, span: Double) {
        let normalized = longitudes.map { longitude in
            let value = longitude.truncatingRemainder(dividingBy: 360)
            return value < 0 ? value + 360 : value
        }.sorted()
        guard normalized.count > 1 else { return (longitudes.first ?? 104.2, 1) }

        var largestGap = -Double.infinity
        var gapEndIndex = 0
        for index in normalized.indices {
            let nextIndex = normalized.index(after: index) == normalized.endIndex ? normalized.startIndex : normalized.index(after: index)
            let next = nextIndex == normalized.startIndex ? normalized[nextIndex] + 360 : normalized[nextIndex]
            let gap = next - normalized[index]
            if gap > largestGap {
                largestGap = gap
                gapEndIndex = nextIndex
            }
        }

        let start = normalized[gapEndIndex]
        let span = 360 - largestGap
        let rawCenter = start + span / 2
        let wrappedCenter = rawCenter.truncatingRemainder(dividingBy: 360)
        return (wrappedCenter > 180 ? wrappedCenter - 360 : wrappedCenter, span)
    }

    private func densestLongitudeGroups(from groups: [MemoryMapGroup]) -> [MemoryMapGroup] {
        guard groups.count >= 8 else { return groups }
        let targetCount = max(1, Int((Double(groups.count) * 0.86).rounded(.up)))
        let normalized = groups.map { group -> (group: MemoryMapGroup, longitude: Double) in
            let value = group.coordinate.longitude.truncatingRemainder(dividingBy: 360)
            return (group, value < 0 ? value + 360 : value)
        }.sorted { $0.longitude < $1.longitude }
        let wrapped = normalized + normalized.map { ($0.group, $0.longitude + 360) }

        var bestStart = 0
        var bestSpan = Double.infinity
        for start in normalized.indices {
            let end = start + targetCount - 1
            guard end < wrapped.count else { break }
            let span = wrapped[end].longitude - wrapped[start].longitude
            if span < bestSpan {
                bestSpan = span
                bestStart = start
            }
        }
        return Array(wrapped[bestStart..<(bestStart + targetCount)]).map(\.group)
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

    private func focus(on story: TravelStory) {
        guard let region = story.region else { return }
        withAnimation(.easeInOut(duration: 0.65)) {
            cameraPosition = .region(region)
            visibleRegion = region
        }
    }

    private func focusFirstSearchResult() {
        guard let first = searchResults.first else { return }
        focus(on: first)
    }
}

private enum SocialKind: String, Identifiable {
    case followers
    case following
    case mutuals
    case likes
    var id: Self { self }
    var title: String {
        switch self {
        case .followers: "粉丝"
        case .following: "关注"
        case .mutuals: "互关"
        case .likes: "获赞"
        }
    }
}

private struct SocialListSheet: View {
    @EnvironmentObject private var session: AppSession
    @Environment(\.dismiss) private var dismiss
    let kind: SocialKind
    @State private var users: [SocialUser] = []
    @State private var selectedUser: SocialUser?
    @State private var notice: String?

    var body: some View {
        NavigationStack {
            Group {
                if kind == .likes {
                    ContentUnavailableView(
                        "获赞来自公开内容",
                        systemImage: "heart.fill",
                        description: Text("主页数字会实时汇总所有已审核公开内容收到的赞。")
                    )
                } else if users.isEmpty {
                    ContentUnavailableView("暂无\(kind.title)", systemImage: "person.2")
                } else {
                    List(users) { user in
                        HStack(spacing: 12) {
                            Button { selectedUser = user } label: {
                                Circle().fill(.teal.gradient).frame(width: 46, height: 46)
                                    .overlay { Text(String(user.nickname.prefix(1))).foregroundStyle(.white) }
                            }
                            .buttonStyle(.plain)
                            Button { selectedUser = user } label: {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(user.nickname).font(.headline)
                                    Text(user.bio ?? user.city ?? "Here 用户").font(.caption).foregroundStyle(.secondary).lineLimit(1)
                                }
                            }
                            .buttonStyle(.plain)
                            Spacer()
                            Button(user.isFollowing == true ? "已关注" : "关注") {
                                Task { await toggle(user) }
                            }
                            .buttonStyle(.bordered)
                            Button {
                                Task { await startChat(user) }
                            } label: { Image(systemName: "message") }
                            .buttonStyle(.bordered)
                        }
                    }
                }
            }
            .navigationTitle(kind.title)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("完成") { dismiss() } } }
            .task { await load() }
            .sheet(item: $selectedUser) { user in
                PublicProfileSheet(userId: user.id)
                    .environmentObject(session)
            }
            .alert("提示", isPresented: Binding(get: { notice != nil }, set: { if !$0 { notice = nil } })) {
                Button("知道了") { notice = nil }
            } message: { Text(notice ?? "") }
        }
    }

    @MainActor private func load() async {
        guard kind != .likes, let token = session.accessToken else { return }
        users = (try? await APIClient.shared.socialUsers(token: token, kind: kind.rawValue)) ?? []
    }

    @MainActor private func toggle(_ user: SocialUser) async {
        guard let token = session.accessToken else { return }
        _ = try? await APIClient.shared.toggleFollow(token: token, userId: user.id)
        await load()
    }

    @MainActor private func startChat(_ user: SocialUser) async {
        guard let token = session.accessToken else { return }
        if (try? await APIClient.shared.directConversation(token: token, userId: user.id)) != nil {
            notice = "已和\(user.nickname)建立会话，可在消息页继续聊天。"
        }
    }
}

private struct PeopleDiscoverySheet: View {
    @EnvironmentObject private var session: AppSession
    @Environment(\.dismiss) private var dismiss
    @State private var people: [SocialUser] = []
    @State private var selectedUser: SocialUser?
    @State private var followingIDs = Set<UUID>()

    var body: some View {
        NavigationStack {
            Group {
                if people.isEmpty {
                    ProgressView("正在寻找热爱地点与回忆的人…")
                } else {
                    List(people) { person in
                        HStack(spacing: 12) {
                            Button { selectedUser = person } label: {
                                Circle()
                                    .fill(.teal.gradient)
                                    .frame(width: 48, height: 48)
                                    .overlay {
                                        Text(String(person.nickname.prefix(1)))
                                            .font(.headline)
                                            .foregroundStyle(.white)
                                    }
                            }
                            .buttonStyle(.plain)

                            Button { selectedUser = person } label: {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(person.nickname).font(.headline)
                                    Text(person.city ?? "正在 Here 留下此刻与回忆")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            .buttonStyle(.plain)

                            Spacer()
                            Button(followingIDs.contains(person.id) ? "已关注" : "关注") {
                                Task { await toggle(person) }
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(followingIDs.contains(person.id) ? .gray : .teal)
                        }
                    }
                }
            }
            .navigationTitle("添加朋友")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                }
            }
            .task { await load() }
            .sheet(item: $selectedUser) { person in
                PublicProfileSheet(userId: person.id)
                    .environmentObject(session)
            }
        }
    }

    @MainActor private func load() async {
        guard let token = session.accessToken else { return }
        async let posts = APIClient.shared.publicFeed(token: token, sessionId: session.recommendationSessionId)
        async let following = APIClient.shared.socialUsers(token: token, kind: "following")
        let loadedPosts = (try? await posts) ?? []
        let loadedFollowing = (try? await following) ?? []
        followingIDs = Set(loadedFollowing.map(\.id))

        var seen = Set<UUID>()
        people = loadedPosts.compactMap { post in
            guard post.user.id != session.user?.id, seen.insert(post.user.id).inserted else { return nil }
            return SocialUser(
                id: post.user.id,
                nickname: post.user.nickname,
                avatarUrl: post.user.avatarUrl,
                bio: nil,
                city: post.place?.city,
                hereId: nil,
                gender: nil,
                birthday: nil,
                interests: nil,
                isFollowing: followingIDs.contains(post.user.id),
                followsYou: nil
            )
        }
    }

    @MainActor private func toggle(_ person: SocialUser) async {
        guard let token = session.accessToken,
              let isFollowing = try? await APIClient.shared.toggleFollow(token: token, userId: person.id) else { return }
        if isFollowing { followingIDs.insert(person.id) }
        else { followingIDs.remove(person.id) }
    }
}

private struct VisitorPrivacySheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ContentUnavailableView {
                Label("新访客", systemImage: "eye.circle.fill")
            } description: {
                Text("Here 不会偷偷记录或公开浏览轨迹。访客功能上线前会先提供关闭入口，并只显示用户明确允许的访问记录。")
            }
            .navigationTitle("主页访客")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium])
    }
}

private struct SettingsView: View {
    @EnvironmentObject private var session: AppSession
    @Environment(\.dismiss) private var dismiss
    @State private var privateByDefault = true
    @State private var nearbyDiscovery = true
    @State private var messagePrivacy = "following"
    @State private var memoryReminders = true
    @State private var preciseLocationWarning = true
    @State private var notice: String?
    @State private var showsDeleteConfirmation = false
    @State private var showsBlockedUsers = false

    var body: some View {
        NavigationStack {
            Form {
                Section("隐私与位置") {
                    Toggle("发布默认仅自己可见", isOn: $privateByDefault)
                    Toggle("允许附近发现公开内容", isOn: $nearbyDiscovery)
                    Toggle("精确地址发布前提醒", isOn: $preciseLocationWarning)
                    Button("黑名单与屏蔽") { showsBlockedUsers = true }
                }
                Section("消息与提醒") {
                    Picker("谁可以给我发私信", selection: $messagePrivacy) {
                        Text("所有人").tag("everyone")
                        Text("我关注的人").tag("following")
                        Text("互相关注").tag("mutuals")
                        Text("任何人都不可以").tag("nobody")
                    }
                    Toggle("此刻与年度回忆提醒", isOn: $memoryReminders)
                }
                Section("内容与账号") {
                    Button("内容审核记录") { notice = "公开内容会先进入审核队列，审核状态可在地点内容中查看。" }
                    Button("导出我的数据") { notice = "数据导出任务已加入后续服务端队列。" }
                    Button("清理本地缓存") { URLCache.shared.removeAllCachedResponses(); notice = "本地图片缓存已清理。" }
                    Button("帮助与反馈") { notice = "测试阶段可直接在项目 Issues 中记录反馈。" }
                    LabeledContent("版本", value: "0.1.0")
                }
                Section {
                    Button("注销账号", role: .destructive) { showsDeleteConfirmation = true }
                    Button("退出登录", role: .destructive) {
                        dismiss()
                        session.logout()
                    }
                }
            }
            .navigationTitle("设置")
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("保存") { Task { await save() } } } }
            .task { loadSettings() }
            .alert("提示", isPresented: Binding(get: { notice != nil }, set: { if !$0 { notice = nil } })) {
                Button("知道了") { notice = nil }
            } message: { Text(notice ?? "") }
            .confirmationDialog("确定注销 Here 账号？", isPresented: $showsDeleteConfirmation, titleVisibility: .visible) {
                Button("永久注销账号", role: .destructive) { Task { await deleteAccount() } }
                Button("取消", role: .cancel) {}
            } message: {
                Text("账号资料会匿名化，发布内容会下架。此操作不可撤销。")
            }
            .sheet(isPresented: $showsBlockedUsers) {
                BlockedUsersSheet().environmentObject(session)
            }
        }
    }

    private func loadSettings() {
        privateByDefault = session.user?.defaultPrivacy != "public"
        nearbyDiscovery = session.user?.allowNearbyDiscovery ?? true
        preciseLocationWarning = session.user?.preciseLocationWarning ?? true
        messagePrivacy = session.user?.messagePrivacy ?? "following"
        memoryReminders = session.user?.memoryReminders ?? true
    }

    @MainActor private func save() async {
        guard let token = session.accessToken else { return }
        do {
            let profile = try await APIClient.shared.updateSettings(
                token: token,
                defaultPrivacy: privateByDefault ? "private" : "public",
                allowNearbyDiscovery: nearbyDiscovery,
                preciseLocationWarning: preciseLocationWarning,
                messagePrivacy: messagePrivacy,
                memoryReminders: memoryReminders
            )
            session.applyProfile(profile)
            dismiss()
        } catch {
            notice = error.localizedDescription
        }
    }

    @MainActor private func deleteAccount() async {
        guard let token = session.accessToken else { return }
        do {
            try await APIClient.shared.deleteAccount(token: token)
            dismiss()
            session.logout()
        } catch {
            notice = error.localizedDescription
        }
    }
}

private struct BlockedUsersSheet: View {
    @EnvironmentObject private var session: AppSession
    @Environment(\.dismiss) private var dismiss
    @State private var users: [SocialUser] = []
    @State private var notice: String?

    var body: some View {
        NavigationStack {
            Group {
                if users.isEmpty {
                    ContentUnavailableView("黑名单为空", systemImage: "person.crop.circle.badge.checkmark", description: Text("拉黑后，对方内容和私信会从你的 Here 中隐藏。"))
                } else {
                    List(users) { user in
                        HStack(spacing: 12) {
                            AsyncImage(url: APIClient.mediaURL(for: user.avatarUrl)) { phase in
                                if let image = phase.image { image.resizable().scaledToFill() }
                                else { Circle().fill(.gray.opacity(0.24)).overlay { Text(String(user.nickname.prefix(1))) } }
                            }
                            .frame(width: 42, height: 42)
                            .clipShape(Circle())
                            VStack(alignment: .leading, spacing: 3) {
                                Text(user.nickname).font(.subheadline.bold())
                                Text(user.bio ?? user.city ?? "已屏蔽用户").font(.caption).foregroundStyle(.secondary).lineLimit(1)
                            }
                            Spacer()
                            Button("解除") { Task { await unblock(user) } }
                                .buttonStyle(.bordered)
                        }
                    }
                }
            }
            .navigationTitle("黑名单")
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("完成") { dismiss() } } }
            .task { await load() }
            .alert("提示", isPresented: Binding(get: { notice != nil }, set: { if !$0 { notice = nil } })) {
                Button("知道了") { notice = nil }
            } message: { Text(notice ?? "") }
        }
    }

    @MainActor private func load() async {
        guard let token = session.accessToken else { return }
        users = (try? await APIClient.shared.blockedUsers(token: token)) ?? []
    }

    @MainActor private func unblock(_ user: SocialUser) async {
        guard let token = session.accessToken else { return }
        do {
            if try await APIClient.shared.toggleBlock(token: token, userId: user.id) == false {
                users.removeAll { $0.id == user.id }
            }
        } catch {
            notice = error.localizedDescription
        }
    }
}

private struct ProfileTopActions: View {
    let onAddFriend: () -> Void
    let onVisitors: () -> Void
    let memoryCount: Int
    let onMemories: () -> Void
    let onSearch: () -> Void
    let onSettings: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            action("添加朋友", icon: "person.badge.plus", action: onAddFriend)
            action("新访客", icon: "clock.arrow.circlepath", action: onVisitors)
            action("回忆", icon: "photo.on.rectangle.angled", badge: memoryCount, action: onMemories)
            action("搜索", icon: "magnifyingglass", action: onSearch)
            Button(action: onSettings) {
                Image(systemName: "line.3.horizontal")
                    .font(.title3.bold())
                    .frame(width: 48, height: 44)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("设置")
        }
        .foregroundStyle(.primary)
        .padding(.horizontal, 6)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(.white.opacity(0.42), lineWidth: 0.8)
        }
    }

    private func action(_ title: String, icon: String, badge: Int = 0, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            ZStack(alignment: .topTrailing) {
                VStack(spacing: 2) {
                    Image(systemName: icon)
                        .font(.caption.bold())
                    Text(title)
                        .font(.caption2.bold())
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                    .frame(maxWidth: .infinity)
                    .frame(height: 48)
                if badge > 0 {
                    Text("\(min(badge, 99))")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(minWidth: 16, minHeight: 16)
                        .background(Color.orange, in: Circle())
                        .offset(x: 2, y: 2)
                }
            }
        }
        .buttonStyle(.plain)
    }
}

private struct MemoryDigestSheet: View {
    @Environment(\.dismiss) private var dismiss
    let digest: MemoryDigest?
    let onOpenPost: (PostSummary) -> Void

    var body: some View {
        NavigationStack {
            Group {
                if let digest, digest.itemCount > 0 {
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 22) {
                            if !digest.onThisDay.isEmpty {
                                memorySection(
                                    title: "往年今日",
                                    subtitle: "同一天曾经留下的地点和画面",
                                    posts: digest.onThisDay
                                )
                            }
                            if !digest.thisMonth.isEmpty {
                                memorySection(
                                    title: "这个月的往年",
                                    subtitle: "从相同月份里重新发现记忆",
                                    posts: digest.thisMonth
                                )
                            }
                            if !digest.years.isEmpty {
                                yearlySection(digest.years)
                            }
                        }
                        .padding(16)
                    }
                } else {
                    ContentUnavailableView(
                        "还没有可回顾的回忆",
                        systemImage: "photo.on.rectangle.angled",
                        description: Text("发布带拍摄时间和地点的内容后，Here 会在合适的时间带你回顾。")
                    )
                }
            }
            .navigationTitle("回忆盒子")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                }
            }
        }
    }

    private func memorySection(title: String, subtitle: String, posts: [PostSummary]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionHeader(title: title, subtitle: subtitle)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(posts) { post in
                        MemoryDigestPostCard(post: post) {
                            onOpenPost(post)
                        }
                    }
                }
            }
        }
    }

    private func yearlySection(_ years: [MemoryYearSummary]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionHeader(title: "年度足迹", subtitle: "按年沉淀下来的地点与记忆")
            ForEach(years) { year in
                Button {
                    if let coverPost = year.coverPost {
                        onOpenPost(coverPost)
                    }
                } label: {
                    HStack(spacing: 12) {
                        AsyncImage(url: year.coverPost?.mediaAssets.first?.displayURL) { phase in
                            if let image = phase.image {
                                image.resizable().scaledToFill()
                            } else {
                                Color.teal.opacity(0.16)
                                    .overlay { Image(systemName: "map.fill").foregroundStyle(.teal) }
                            }
                        }
                        .frame(width: 78, height: 78)
                        .clipShape(RoundedRectangle(cornerRadius: 8))

                        VStack(alignment: .leading, spacing: 5) {
                            Text(verbatim: "\(year.year) 年")
                                .font(.headline)
                            Text("\(year.placeCount) 个地点 · \(year.postCount) 段回忆")
                                .font(.subheadline)
                            Text(year.cities.isEmpty ? "记录中的足迹" : year.cities.prefix(3).joined(separator: " · "))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                        Spacer()
                        if year.coverPost != nil {
                            Image(systemName: "chevron.right")
                                .font(.caption.bold())
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(10)
                    .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 8))
                }
                .buttonStyle(.plain)
                .disabled(year.coverPost == nil)
            }
        }
    }

    private func sectionHeader(title: String, subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(.title3.bold())
            Text(subtitle).font(.caption).foregroundStyle(.secondary)
        }
    }
}

private struct MemoryDigestPostCard: View {
    let post: PostSummary
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 7) {
                AsyncImage(url: post.mediaAssets.first?.displayURL) { phase in
                    if let image = phase.image {
                        image.resizable().scaledToFill()
                    } else {
                        Color.gray.opacity(0.16)
                            .overlay { Image(systemName: "photo").foregroundStyle(.secondary) }
                    }
                }
                .frame(width: 172, height: 112)
                .clipped()
                .clipShape(RoundedRectangle(cornerRadius: 8))

                Text(post.place?.name ?? "一段回忆")
                    .font(.subheadline.bold())
                    .lineLimit(1)
                Text(post.memoryTimeText)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            .frame(width: 172, alignment: .leading)
        }
        .buttonStyle(.plain)
    }
}

private struct ProfileIdentityHeader: View {
    let user: UserProfile?
    let stats: ProfileStats
    let onEdit: () -> Void
    let onStat: (SocialKind) -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Button(action: onEdit) {
                AsyncImage(url: APIClient.mediaURL(for: user?.avatarUrl)) { phase in
                    if let image = phase.image { image.resizable().scaledToFill() }
                    else {
                        Circle().fill(LinearGradient(colors: [.teal, .orange], startPoint: .topLeading, endPoint: .bottomTrailing))
                            .overlay { Text(String(user?.nickname.prefix(1) ?? "H")).font(.title.bold()).foregroundStyle(.white) }
                    }
                }
                .frame(width: 78, height: 78).clipShape(Circle())
                .overlay { Circle().stroke(.white.opacity(0.8), lineWidth: 2) }
            }.buttonStyle(.plain)

            VStack(alignment: .leading, spacing: 9) {
                HStack(alignment: .top, spacing: 8) {
                    Button(action: onEdit) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(user?.nickname ?? "Here 用户").font(.headline).lineLimit(1)
                            Text("ID \(user?.hereId ?? user?.id.uuidString.prefix(8).lowercased() ?? "new-user")")
                                .font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                        }
                    }.buttonStyle(.plain).frame(width: 112, alignment: .leading)
                    HStack(spacing: 0) {
                        ProfileStat(value: stats.followers, label: "粉丝") { onStat(.followers) }
                        ProfileStat(value: stats.following, label: "关注") { onStat(.following) }
                        ProfileStat(value: stats.mutuals, label: "互关") { onStat(.mutuals) }
                        ProfileStat(value: stats.likes, label: "获赞") { onStat(.likes) }
                    }
                }
                Text(user?.bio?.isEmpty == false ? user?.bio ?? "" : "把去过的地方，慢慢留成一张地图。")
                    .font(.subheadline.weight(.medium)).lineLimit(2)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .foregroundStyle(.primary)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .stroke(.white.opacity(0.42), lineWidth: 0.8)
        }
        .shadow(color: .black.opacity(0.08), radius: 12, y: 5)
    }
}

private struct EditProfileSheet: View {
    @EnvironmentObject private var session: AppSession
    @Environment(\.dismiss) private var dismiss
    @State private var nickname = ""
    @State private var bio = ""
    @State private var gender = "unspecified"
    @State private var birthday = Calendar.current.date(byAdding: .year, value: -25, to: Date()) ?? Date()
    @State private var interests = ""
    @State private var avatarItem: PhotosPickerItem?
    @State private var notice: String?
    @State private var isSaving = false

    var body: some View {
        let avatarURL = APIClient.mediaURL(for: session.user?.avatarUrl)
        let avatarInitial = String(nickname.prefix(1))
        NavigationStack {
            Form {
                Section {
                    HStack {
                        Spacer()
                        PhotosPicker(selection: $avatarItem, matching: .images) {
                            VStack(spacing: 8) {
                                AsyncImage(url: avatarURL) { phase in
                                    if let image = phase.image { image.resizable().scaledToFill() }
                                    else { Circle().fill(.teal.gradient).overlay { Text(avatarInitial).font(.title).foregroundStyle(.white) } }
                                }
                                .frame(width: 88, height: 88).clipShape(Circle())
                                Text("更换头像").font(.caption).foregroundStyle(.teal)
                            }
                        }
                        Spacer()
                    }
                }
                Section("基本资料") {
                    TextField("用户名", text: $nickname)
                    LabeledContent("Here ID", value: session.user?.hereId ?? "自动生成")
                    TextField("个性签名", text: $bio, axis: .vertical).lineLimit(2...4)
                    Picker("性别", selection: $gender) {
                        Text("不公开").tag("unspecified"); Text("女").tag("female"); Text("男").tag("male"); Text("其他").tag("other")
                    }
                    DatePicker("生日", selection: $birthday, in: ...Date(), displayedComponents: .date)
                }
                Section("兴趣画像") {
                    TextField("旅行、摄影、校园、美食", text: $interests)
                    Text("用顿号或逗号分隔，用于优化附近和推荐内容。").font(.caption).foregroundStyle(.secondary)
                }
            }
            .navigationTitle("编辑资料")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button(isSaving ? "保存中" : "保存") { Task { await save() } }.disabled(isSaving || nickname.isEmpty) }
            }
            .task { load() }
            .alert("保存失败", isPresented: Binding(get: { notice != nil }, set: { if !$0 { notice = nil } })) { Button("知道了") {} } message: { Text(notice ?? "") }
        }
    }

    private func load() {
        nickname = session.user?.nickname ?? ""
        bio = session.user?.bio ?? ""
        gender = session.user?.gender ?? "unspecified"
        interests = (session.user?.interests ?? []).joined(separator: "、")
        if let raw = session.user?.birthday, let date = ISO8601DateFormatter().date(from: raw) { birthday = date }
    }

    @MainActor private func save() async {
        guard let token = session.accessToken else { return }
        isSaving = true; defer { isSaving = false }
        do {
            if let avatarItem, let data = try await avatarItem.loadTransferable(type: Data.self), let image = UIImage(data: data), let jpeg = image.jpegData(compressionQuality: 0.82) {
                session.applyProfile(try await APIClient.shared.uploadAvatar(token: token, data: jpeg))
            }
            let tags = interests.components(separatedBy: CharacterSet(charactersIn: "、,， ")).filter { !$0.isEmpty }
            session.applyProfile(try await APIClient.shared.updateProfile(token: token, nickname: nickname, bio: bio, gender: gender, birthday: birthday, interests: tags))
            dismiss()
        } catch { notice = error.localizedDescription }
    }
}

private struct ProfileStat: View {
    let value: Int
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 2) {
                Text(value.compactCount)
                    .font(.subheadline.bold())
                    .lineLimit(1)
                    .minimumScaleFactor(0.65)
                Text(label)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.plain)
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

    private var markerSize: CGFloat {
        cluster.groups.count > 1 ? 58 : 48
    }

    var body: some View {
        Button(action: action) {
            ZStack(alignment: .bottomTrailing) {
                AsyncImage(url: cluster.previewURL) { phase in
                    if let image = phase.image {
                        image.resizable().scaledToFill()
                    } else {
                        LinearGradient(colors: [.teal.opacity(0.8), .orange.opacity(0.75)], startPoint: .top, endPoint: .bottom)
                            .overlay { Image(systemName: "photo").foregroundStyle(.white) }
                    }
                }
                .frame(width: markerSize, height: markerSize)
                .clipped()

                HStack(spacing: 3) {
                    if cluster.containsVideo { Image(systemName: "play.fill") }
                    Text("\(cluster.postCount)")
                }
                .font(.caption2.bold())
                .foregroundStyle(.white)
                .frame(minWidth: 20, minHeight: 20)
                .padding(.horizontal, 4)
                .background(.black.opacity(0.58), in: Capsule())
                .overlay { Capsule().stroke(.white.opacity(0.82), lineWidth: 1) }
                .offset(x: 6, y: 5)
            }
            .frame(width: markerSize, height: markerSize)
            .clipShape(Circle())
            .overlay {
                Circle().stroke(.white, lineWidth: 3)
            }
            .shadow(color: .black.opacity(0.28), radius: 5, y: 3)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(cluster.title)，\(cluster.postCount) 条内容")
    }
}

private struct ProfileGlobeView: View {
    let groups: [MemoryMapGroup]
    let onGroup: (MemoryMapGroup) -> Void
    let onCluster: (MemoryMapCluster) -> Void
    @State private var position: MapCameraPosition = .automatic

    private var center: CLLocationCoordinate2D {
        guard !groups.isEmpty else { return CLLocationCoordinate2D(latitude: 28, longitude: 110) }
        let latitudes = groups.map(\.coordinate.latitude)
        let longitudes = groups.map(\.coordinate.longitude)
        return CLLocationCoordinate2D(
            latitude: ((latitudes.min() ?? 0) + (latitudes.max() ?? 0)) / 2,
            longitude: longitudes.reduce(0, +) / Double(longitudes.count)
        )
    }

    private var initialPosition: MapCameraPosition {
        .camera(MapCamera(centerCoordinate: center, distance: 62_000_000, heading: 0, pitch: 0))
    }

    private var clusters: [MemoryMapCluster] {
        let grouped = Dictionary(grouping: groups) { group in
            let lon = normalized(group.coordinate.longitude)
            let row = Int(floor(group.coordinate.latitude / 7))
            let column = Int(floor(lon / 7))
            return "\(row):\(column)"
        }
        return grouped.map { key, groups in MemoryMapCluster(id: "globe-\(key)", groups: groups) }
    }

    var body: some View {
        Map(position: $position, interactionModes: .all) {
            ForEach(clusters) { cluster in
                Annotation(cluster.title, coordinate: cluster.coordinate, anchor: .center) {
                    MapPhotoMarker(cluster: cluster) {
                        if cluster.groups.count == 1, let group = cluster.groups.first {
                            onGroup(group)
                        } else {
                            onCluster(cluster)
                        }
                    }
                    .scaleEffect(cluster.groups.count > 1 ? 0.8 : 0.68)
                }
            }
        }
        .mapStyle(.hybrid(elevation: .realistic))
        .mapControls {
            MapCompass()
            MapScaleView()
        }
        .saturation(1.16)
        .contrast(1.04)
        .overlay {
            LinearGradient(
                colors: [.black.opacity(0.3), .clear, .black.opacity(0.16)],
                startPoint: .top,
                endPoint: .bottom
            )
            .allowsHitTesting(false)
        }
        .onAppear { position = initialPosition }
        .onChange(of: groups.count) { _, _ in position = initialPosition }
    }

    private func normalized(_ longitude: Double) -> Double {
        let value = longitude.truncatingRemainder(dividingBy: 360)
        return value < 0 ? value + 360 : value
    }
}

private struct TravelStory: Identifiable {
    let id: String
    let title: String
    let subtitle: String
    let posts: [PostSummary]

    var coordinates: [CLLocationCoordinate2D] {
        posts.compactMap(\.coordinate)
    }

    var region: MKCoordinateRegion? {
        let coordinates = coordinates
        guard !coordinates.isEmpty else { return nil }
        let latitudes = coordinates.map(\.latitude)
        let longitudes = coordinates.map(\.longitude)
        let latitudeDelta = (latitudes.max() ?? 0) - (latitudes.min() ?? 0)
        let longitudeDelta = (longitudes.max() ?? 0) - (longitudes.min() ?? 0)
        return MKCoordinateRegion(
            center: CLLocationCoordinate2D(
                latitude: ((latitudes.max() ?? 0) + (latitudes.min() ?? 0)) / 2 + min(150, max(0.45, latitudeDelta * 1.7)) * 0.22,
                longitude: ((longitudes.max() ?? 0) + (longitudes.min() ?? 0)) / 2
            ),
            span: MKCoordinateSpan(
                latitudeDelta: min(150, max(0.45, latitudeDelta * 1.7)),
                longitudeDelta: min(330, max(0.45, longitudeDelta * 1.45))
            )
        )
    }

    var distanceKm: Int {
        let coordinates = coordinates
        guard coordinates.count > 1 else { return 0 }
        let total = zip(coordinates, coordinates.dropFirst()).reduce(0.0) { result, pair in
            result + Self.distanceKm(from: pair.0, to: pair.1)
        }
        return Int(total.rounded())
    }

    var dayCount: Int {
        let dates = posts.compactMap(\.memoryDate)
        guard let first = dates.min(), let last = dates.max() else { return 1 }
        return max(1, Calendar.current.dateComponents([.day], from: first, to: last).day ?? 1) + 1
    }

    var publicCount: Int {
        posts.filter { $0.visibility == "public" && $0.status == "published" }.count
    }

    var privateCount: Int {
        posts.filter { $0.visibility != "public" || $0.status != "published" }.count
    }

    var coverURL: URL? {
        posts.first?.mediaAssets.first?.displayURL
    }

    static func makeStories(from posts: [PostSummary]) -> [TravelStory] {
        let routePosts = posts
            .filter { $0.coordinate != nil && $0.status != "deleted" }
            .sorted { ($0.shotAt ?? $0.publishedAt ?? $0.createdAt) < ($1.shotAt ?? $1.publishedAt ?? $1.createdAt) }
        guard routePosts.count >= 2 else { return [] }

        let fullTitle = routePosts.compactMap { $0.place?.province }.uniqued().prefix(3).joined(separator: " - ")
        var stories = [
            TravelStory(
                id: "all-footprints",
                title: fullTitle.isEmpty ? "我的旅行足迹" : fullTitle,
                subtitle: "全部照片和视频串成的路线",
                posts: routePosts
            )
        ]

        let groupedByProvince = Dictionary(grouping: routePosts) { post in
            post.place?.province ?? post.place?.city ?? "未知路线"
        }
        let provinceStories = groupedByProvince.values.compactMap { group -> TravelStory? in
            let ordered = group.sorted { ($0.shotAt ?? $0.createdAt) < ($1.shotAt ?? $1.createdAt) }
            guard ordered.count >= 2, let name = ordered.first?.place?.province ?? ordered.first?.place?.city else { return nil }
            return TravelStory(
                id: "province-\(name)",
                title: "\(name) 旅行",
                subtitle: "这一段里的公开与私密回忆",
                posts: ordered
            )
        }
        .sorted { $0.posts.count > $1.posts.count }

        stories.append(contentsOf: provinceStories.prefix(5))
        return stories
    }

    private static func distanceKm(from: CLLocationCoordinate2D, to: CLLocationCoordinate2D) -> Double {
        let radians = { (degrees: Double) in degrees * .pi / 180 }
        let latitudeDelta = radians(to.latitude - from.latitude)
        let longitudeDelta = radians(to.longitude - from.longitude)
        let startLatitude = radians(from.latitude)
        let endLatitude = radians(to.latitude)
        let a = sin(latitudeDelta / 2) * sin(latitudeDelta / 2)
            + cos(startLatitude) * cos(endLatitude) * sin(longitudeDelta / 2) * sin(longitudeDelta / 2)
        return 6371 * 2 * atan2(sqrt(a), sqrt(1 - a))
    }
}

private struct TravelStoryRail: View {
    let stories: [TravelStory]
    let onSelect: (TravelStory) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack {
                Label("旅行故事", systemImage: "point.topleft.down.curvedto.point.bottomright.up")
                    .font(.headline)
                Spacer()
                Text("照片/视频可点开")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(stories) { story in
                        Button { onSelect(story) } label: {
                            TravelStoryCard(story: story)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .padding(12)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .padding(.horizontal, 12)
    }
}

private struct TravelStoryCard: View {
    let story: TravelStory

    var body: some View {
        HStack(spacing: 10) {
            AsyncImage(url: story.coverURL) { phase in
                if let image = phase.image { image.resizable().scaledToFill() }
                else { LinearGradient(colors: [.teal, .orange], startPoint: .topLeading, endPoint: .bottomTrailing) }
            }
            .frame(width: 58, height: 58)
            .clipShape(Circle())
            .overlay { Circle().stroke(.white.opacity(0.82), lineWidth: 2) }
            .overlay(alignment: .bottomTrailing) {
                Image(systemName: "play.fill")
                    .font(.caption2.bold())
                    .foregroundStyle(.white)
                    .padding(5)
                    .background(.black.opacity(0.54), in: Circle())
                    .padding(4)
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(story.title)
                    .font(.subheadline.bold())
                    .lineLimit(1)
                Text("\(story.posts.count) 段 · \(story.dayCount) 天 · \(story.distanceKm) km")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Text("\(story.publicCount) 公开 · \(story.privateCount) 私密/审核")
                    .font(.caption2.bold())
                    .foregroundStyle(.teal)
            }
            .frame(width: 150, alignment: .leading)
        }
        .padding(8)
        .background(Color.white.opacity(0.72), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}

private struct StoryStepMarker: View {
    let index: Int
    let post: PostSummary

    var body: some View {
        ZStack(alignment: .topTrailing) {
            AsyncImage(url: post.mediaAssets.first?.displayURL) { phase in
                if let image = phase.image { image.resizable().scaledToFill() }
                else { Color.teal.overlay { Image(systemName: "photo").foregroundStyle(.white) } }
            }
            .frame(width: 48, height: 48)
            .clipShape(Circle())
            .overlay { Circle().stroke(.white, lineWidth: 3) }

            Text("\(index)")
                .font(.caption2.bold())
                .foregroundStyle(.white)
                .frame(width: 20, height: 20)
                .background(.teal, in: Circle())
                .overlay { Circle().stroke(.white, lineWidth: 1.5) }
        }
        .shadow(color: .black.opacity(0.24), radius: 5, y: 3)
    }
}

private struct TravelStorySheet: View {
    @Environment(\.dismiss) private var dismiss
    let story: TravelStory
    let onOpenPost: (PostSummary) -> Void

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(story.title)
                            .font(.title2.bold())
                        Text(story.subtitle)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        HStack(spacing: 10) {
                            storyMetric("\(story.dayCount)", "天")
                            storyMetric("\(story.distanceKm)", "公里")
                            storyMetric("\(story.publicCount)", "公开")
                            storyMetric("\(story.privateCount)", "私密")
                        }
                    }
                    .padding(.horizontal, 18)
                    .padding(.top, 12)

                    ForEach(Array(story.posts.enumerated()), id: \.element.id) { index, post in
                        Button { onOpenPost(post) } label: {
                            HStack(spacing: 12) {
                                StoryStepMarker(index: index + 1, post: post)
                                VStack(alignment: .leading, spacing: 5) {
                                    Text(post.place?.name ?? "回忆地点")
                                        .font(.headline)
                                        .lineLimit(1)
                                    Text(post.description ?? post.title ?? post.memoryTimeText)
                                        .font(.subheadline)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(2)
                                    HStack {
                                        Label(post.memoryTimeText, systemImage: post.mediaAssets.first?.mediaType == "video" ? "play.circle.fill" : "photo.fill")
                                        Label(post.statusLabel, systemImage: post.statusIcon)
                                    }
                                    .font(.caption2)
                                    .foregroundStyle(.teal)
                                }
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .foregroundStyle(.tertiary)
                            }
                            .padding(12)
                            .background(Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                            .padding(.horizontal, 14)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.bottom, 20)
            }
            .navigationTitle("旅行故事")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("完成") { dismiss() } } }
        }
        .presentationDetents([.medium, .large])
    }

    private func storyMetric(_ value: String, _ label: String) -> some View {
        VStack(spacing: 2) {
            Text(value).font(.headline)
            Text(label).font(.caption2).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .background(Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

private struct MemoryGroupSheet: View {
    @Environment(\.dismiss) private var dismiss
    let group: MemoryMapGroup
    let onOpenPost: (PostSummary) -> Void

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
                            Button { onOpenPost(post) } label: {
                                HStack(spacing: 10) {
                                    VStack(alignment: .leading, spacing: 5) {
                                        Text(post.description ?? post.title ?? "一段留在这里的回忆")
                                        Label(post.statusLabel, systemImage: post.statusIcon)
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    Image(systemName: "chevron.right")
                                        .foregroundStyle(.tertiary)
                                }
                                .padding(12)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                            }
                            .buttonStyle(.plain)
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

private extension PostSummary {
    var coordinate: CLLocationCoordinate2D? {
        guard let latitude = latitude?.value, let longitude = longitude?.value else { return nil }
        return CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }

    var memoryDate: Date? {
        let parser = ISO8601DateFormatter()
        parser.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = parser.date(from: shotAt ?? publishedAt ?? createdAt) { return date }
        parser.formatOptions = [.withInternetDateTime]
        return parser.date(from: shotAt ?? publishedAt ?? createdAt)
    }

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

private extension Sequence where Element: Hashable {
    func uniqued() -> [Element] {
        var seen = Set<Element>()
        return filter { seen.insert($0).inserted }
    }
}
