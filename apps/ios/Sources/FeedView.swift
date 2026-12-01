import AVKit
import MapKit
import SwiftUI

struct FeedView: View {
    @EnvironmentObject private var session: AppSession
    @EnvironmentObject private var events: AppEventCenter
    @StateObject private var locationManager = LocationManager()
    @State private var recommendedPosts: [PostSummary] = []
    @State private var nearbyPosts: [PostSummary] = []
    @State private var followingPosts: [PostSummary] = []
    @State private var followingUsers: [SocialUser] = []
    @State private var selectedChannel = FeedChannel.initialSelection
    @State private var nearbyMode = NearbyMode.map
    @State private var followingMode = FollowingMode.feed
    @State private var nearbyRadiusKm = 10.0
    @State private var nearbyTimeRange = "all"
    @State private var nearbySort = "hot"
    @State private var commentsPost: PostSummary?
    @State private var profileUser: PostUser?
    @State private var sharePost: PostSummary?
    @State private var detailPost: PostSummary?
    @State private var locationSelection: LocationSelection?
    @State private var isLoading = false
    @State private var errorMessage: String?
#if DEBUG
    @State private var didOpenQAOverlay = false
#endif

    var body: some View {
        NavigationStack {
            ZStack {
                Color.black.ignoresSafeArea()
                channelContent
            }
            .safeAreaInset(edge: .top, spacing: 0) {
                FeedChannelHeader(
                    selection: $selectedChannel,
                    isLoading: isLoading,
                    accessoryIcon: accessoryIcon,
                    accessoryLabel: accessoryLabel,
                    accessoryAction: toggleChannelPresentation
                )
            }
            .toolbar(.hidden, for: .navigationBar)
            .task { await loadAllChannels() }
            .onChange(of: locationManager.location) { _, location in
                guard let coordinate = location?.coordinate else { return }
                Task { await loadNearby(latitude: coordinate.latitude, longitude: coordinate.longitude) }
            }
            .onChange(of: nearbyRadiusKm) { _, _ in Task { await reloadNearby() } }
            .onChange(of: nearbyTimeRange) { _, _ in Task { await reloadNearby() } }
            .onChange(of: nearbySort) { _, _ in Task { await reloadNearby() } }
            .onChange(of: events.contentRevision) { _, _ in Task { await loadAllChannels() } }
            .sheet(item: $commentsPost) { post in
                CommentsSheet(post: post)
                    .environmentObject(session)
            }
            .sheet(item: $profileUser) { user in
                PublicProfileSheet(userId: user.id)
                    .environmentObject(session)
            }
            .sheet(item: $sharePost) { post in
                ShareToChatSheet(post: post)
                    .environmentObject(session)
            }
            .sheet(item: $locationSelection) { location in
                LocationDetailView(location: location)
                    .environmentObject(session)
            }
            .fullScreenCover(item: $detailPost) { post in
                PostDetailView(post: post)
                    .environmentObject(session)
            }
        }
    }

    @ViewBuilder
    private var channelContent: some View {
        if isLoading && recommendedPosts.isEmpty {
            ProgressView("正在寻找此刻的热门地点…")
                .tint(.white)
                .foregroundStyle(.white)
        } else if let errorMessage, recommendedPosts.isEmpty {
            ContentUnavailableView {
                Label("暂时连不上 Here", systemImage: "wifi.exclamationmark")
            } description: {
                Text(errorMessage)
            } actions: {
                Button("重新加载") { Task { await loadAllChannels() } }
            }
            .foregroundStyle(.white)
        } else {
            switch selectedChannel {
            case .recommended:
                immersiveFeed(posts: recommendedPosts)
            case .nearby:
                VStack(spacing: 0) {
                    NearbyFilterBar(radiusKm: $nearbyRadiusKm, timeRange: $nearbyTimeRange, sort: $nearbySort)
                    if nearbyMode == .map {
                        NearbyPostMap(posts: nearbyPosts) { detailPost = $0 }
                    } else {
                        immersiveFeed(posts: nearbyPosts)
                    }
                }
            case .following:
                if followingMode == .feed {
                    immersiveFeed(posts: followingPosts)
                } else {
                    FollowingUpdatesList(users: followingUsers, posts: followingPosts) { user in
                        profileUser = PostUser(id: user.id, nickname: user.nickname, avatarUrl: user.avatarUrl)
                    }
                }
            case .travel:
                TravelDiscoveryView(posts: recommendedPosts) { post in
                    detailPost = post
                } onUser: { user in
                    profileUser = user
                }
            }
        }
    }

    private func immersiveFeed(posts: [PostSummary]) -> some View {
        Group {
            if posts.isEmpty {
                ContentUnavailableView(
                    selectedChannel == .nearby ? "附近暂时没有公开内容" : "关注的人还没有更新",
                    systemImage: selectedChannel == .nearby ? "location.slash" : "person.2.slash",
                    description: Text("换个地点或稍后再来看看。")
                )
                .foregroundStyle(.white)
            } else {
                ScrollView(.vertical) {
                    LazyVStack(spacing: 0) {
                        ForEach(Array(posts.enumerated()), id: \.element.id) { position, post in
                            ImmersivePostView(
                                post: post,
                                feedPosition: position,
                                onAvatar: { profileUser = post.user },
                                onComments: { commentsPost = post },
                                onShare: { sharePost = post },
                                onLocation: { locationSelection = LocationSelection(post: post, relatedPosts: posts) },
                                onNotInterested: { hideFromCurrentFeed(post.id) }
                            )
                            .environmentObject(session)
                            .containerRelativeFrame(.vertical)
                            .id(post.id)
                        }
                    }
                    .scrollTargetLayout()
                }
                .scrollIndicators(.hidden)
                .scrollTargetBehavior(.paging)
                .refreshable { await loadAllChannels() }
            }
        }
    }

    private var accessoryIcon: String? {
        switch selectedChannel {
        case .recommended, .travel: nil
        case .nearby: nearbyMode == .map ? "rectangle.stack.fill" : "map.fill"
        case .following: followingMode == .feed ? "person.2.fill" : "play.rectangle.fill"
        }
    }

    private var accessoryLabel: String {
        switch selectedChannel {
        case .recommended, .travel: ""
        case .nearby: nearbyMode == .map ? "切换内容流" : "切换附近地图"
        case .following: followingMode == .feed ? "切换关注列表" : "切换关注内容流"
        }
    }

    private func toggleChannelPresentation() {
        withAnimation(.snappy) {
            if selectedChannel == .nearby {
                nearbyMode = nearbyMode == .map ? .feed : .map
            } else if selectedChannel == .following {
                followingMode = followingMode == .feed ? .list : .feed
            }
        }
    }

    @MainActor
    private func loadAllChannels() async {
        guard let token = session.accessToken else { return }
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        let liveCoordinate = locationManager.location?.coordinate
        let coordinate = liveCoordinate
            ?? CLLocationCoordinate2D(latitude: 31.2304, longitude: 121.4737)
        do {
            async let recommended = APIClient.shared.publicFeed(
                token: token,
                sessionId: session.recommendationSessionId,
                latitude: liveCoordinate?.latitude,
                longitude: liveCoordinate?.longitude
            )
            async let nearby = APIClient.shared.nearbyPosts(
                latitude: coordinate.latitude,
                longitude: coordinate.longitude,
                radiusKm: nearbyRadiusKm,
                timeRange: nearbyTimeRange,
                sort: nearbySort,
                token: token
            )
            async let following = APIClient.shared.followingFeed(token: token)
            async let users = APIClient.shared.socialUsers(token: token, kind: "following")
            let loaded = try await (recommended, nearby, following, users)
            recommendedPosts = loaded.0
            nearbyPosts = loaded.1
            followingPosts = loaded.2
            followingUsers = loaded.3
#if DEBUG
            if !didOpenQAOverlay, let first = recommendedPosts.first {
                switch ProcessInfo.processInfo.environment["HERE_QA_OVERLAY"] {
                case "comments": commentsPost = first
                case "location": locationSelection = LocationSelection(post: first, relatedPosts: recommendedPosts)
                case "postDetail": detailPost = first
                default: break
                }
                didOpenQAOverlay = true
            }
#endif
        } catch {
            if !session.logoutIfUnauthorized(error) {
                errorMessage = error.localizedDescription
            }
        }
    }

    @MainActor
    private func loadNearby(latitude: Double, longitude: Double) async {
        let loaded = (try? await APIClient.shared.nearbyPosts(
            latitude: latitude,
            longitude: longitude,
            radiusKm: nearbyRadiusKm,
            timeRange: nearbyTimeRange,
            sort: nearbySort,
            token: session.accessToken
        )) ?? []
        nearbyPosts = loaded
    }

    @MainActor
    private func reloadNearby() async {
        let coordinate = locationManager.location?.coordinate
            ?? CLLocationCoordinate2D(latitude: 31.2304, longitude: 121.4737)
        await loadNearby(latitude: coordinate.latitude, longitude: coordinate.longitude)
    }

    private func hideFromCurrentFeed(_ postId: UUID) {
        switch selectedChannel {
        case .recommended, .travel:
            recommendedPosts.removeAll { $0.id == postId }
        case .nearby:
            nearbyPosts.removeAll { $0.id == postId }
        case .following:
            followingPosts.removeAll { $0.id == postId }
        }
    }
}

private enum FeedChannel: String, CaseIterable, Identifiable {
    case recommended
    case nearby
    case following
    case travel
    var id: Self { self }
    static var initialSelection: Self {
#if DEBUG
        ProcessInfo.processInfo.arguments.contains("-hereStartTravel") ? .travel : .recommended
#else
        .recommended
#endif
    }
    var title: String {
        switch self {
        case .recommended: "推荐"
        case .nearby: "附近"
        case .following: "关注"
        case .travel: "旅行"
        }
    }
}

private enum NearbyMode { case map, feed }
private enum FollowingMode { case feed, list }

private struct NearbyFilterBar: View {
    @Binding var radiusKm: Double
    @Binding var timeRange: String
    @Binding var sort: String

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                Menu {
                    Button("100 米") { radiusKm = 0.1 }
                    Button("500 米") { radiusKm = 0.5 }
                    Button("1 公里") { radiusKm = 1 }
                    Button("5 公里") { radiusKm = 5 }
                    Button("10 公里") { radiusKm = 10 }
                } label: {
                    Label(radiusTitle, systemImage: "location.circle.fill")
                }
                filter("今天", value: "today")
                filter("本周", value: "week")
                filter("本月", value: "month")
                filter("全部回忆", value: "all")
                Menu {
                    Button("最新") { sort = "latest" }
                    Button("热门") { sort = "hot" }
                    Button("历史") { sort = "history" }
                } label: {
                    Label(sortTitle, systemImage: "arrow.up.arrow.down.circle.fill")
                        .padding(.horizontal, 11)
                        .padding(.vertical, 7)
                        .background(Color.white.opacity(0.14), in: Capsule())
                }
            }
            .font(.caption.bold())
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
        }
        .foregroundStyle(.white)
        .background(.black.opacity(0.82))
    }

    private var radiusTitle: String {
        if radiusKm < 0.2 { return "100m" }
        if radiusKm < 0.8 { return "500m" }
        if radiusKm < 2 { return "1km" }
        if radiusKm < 8 { return "5km" }
        return "10km"
    }

    private var sortTitle: String {
        switch sort {
        case "latest": "最新"
        case "history": "历史"
        default: "热门"
        }
    }

    private func filter(_ title: String, value: String) -> some View {
        Button(title) { timeRange = value }
            .padding(.horizontal, 11)
            .padding(.vertical, 7)
            .background(timeRange == value ? Color.teal : Color.white.opacity(0.14), in: Capsule())
    }
}

private struct FeedChannelHeader: View {
    @Binding var selection: FeedChannel
    let isLoading: Bool
    let accessoryIcon: String?
    let accessoryLabel: String
    let accessoryAction: () -> Void
    @Namespace private var selectionIndicator

    var body: some View {
        ZStack {
            HStack {
                Text("HERE")
                    .font(.caption.bold())
                    .tracking(3.5)
                    .foregroundStyle(.white.opacity(0.82))
                Spacer()
                if let accessoryIcon {
                    Button(action: accessoryAction) {
                        Image(systemName: accessoryIcon)
                            .font(.title3)
                            .frame(width: 36, height: 36)
                    }
                    .accessibilityLabel(accessoryLabel)
                }
            }

            HStack(spacing: 20) {
                ForEach(FeedChannel.allCases) { channel in
                    Button {
                        withAnimation(.snappy(duration: 0.24)) { selection = channel }
                    } label: {
                        VStack(spacing: 5) {
                            Text(channel.title)
                                .font(.subheadline.weight(selection == channel ? .bold : .medium))
                            ZStack {
                                Color.clear
                                if selection == channel {
                                    Capsule()
                                        .fill(.white)
                                        .matchedGeometryEffect(id: "feed-channel", in: selectionIndicator)
                                }
                            }
                            .frame(width: 20, height: 3)
                        }
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(selection == channel ? .white : .white.opacity(0.58))
                }
            }
        }
        .frame(height: 50)
        .padding(.horizontal, 16)
        .background(.black.opacity(0.82))
        .overlay(alignment: .bottomLeading) {
            if isLoading { Rectangle().fill(.white).frame(width: 70, height: 2) }
        }
    }
}

struct ImmersivePostView: View {
    @EnvironmentObject private var session: AppSession
    let post: PostSummary
    let feedPosition: Int
    let onAvatar: () -> Void
    let onComments: () -> Void
    let onShare: () -> Void
    let onLocation: () -> Void
    let onNotInterested: () -> Void
    @State private var liked = false
    @State private var likeCount: Int
    @State private var isTogglingLike = false
    @State private var didTrackImpression = false
    @State private var appearedAt: Date?

    init(
        post: PostSummary,
        feedPosition: Int,
        onAvatar: @escaping () -> Void,
        onComments: @escaping () -> Void,
        onShare: @escaping () -> Void,
        onLocation: @escaping () -> Void,
        onNotInterested: @escaping () -> Void
    ) {
        self.post = post
        self.feedPosition = feedPosition
        self.onAvatar = onAvatar
        self.onComments = onComments
        self.onShare = onShare
        self.onLocation = onLocation
        self.onNotInterested = onNotInterested
        _liked = State(initialValue: post.liked ?? false)
        _likeCount = State(initialValue: post.likeCount)
    }

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                FeedMediaView(media: post.mediaAssets.first)
                    .frame(width: proxy.size.width, height: proxy.size.height)
                    .clipped()

                LinearGradient(colors: [.black.opacity(0.05), .clear, .black.opacity(0.84)], startPoint: .top, endPoint: .bottom)

                VStack(alignment: .leading, spacing: 9) {
                    Spacer()
                    Button {
                        trackSecondaryEvent("creator_profile_visit")
                        onAvatar()
                    } label: {
                        Text("@\(post.user.nickname)")
                            .font(.headline)
                    }
                    .buttonStyle(.plain)
                    Text(post.description ?? post.title ?? "一段留在这里的回忆")
                        .font(.body)
                        .lineLimit(3)
                    if let place = post.place {
                        Button {
                            trackSecondaryEvent("location_click")
                            onLocation()
                        } label: {
                            Label(place.name, systemImage: "mappin.and.ellipse")
                                .font(.subheadline.bold())
                                .padding(.horizontal, 11).padding(.vertical, 7)
                                .background(.black.opacity(0.34), in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                    HStack(spacing: 8) {
                        Label(post.memoryKindLabel, systemImage: post.memoryKindIcon)
                            .font(.caption.bold())
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5)
                            .background(.ultraThinMaterial, in: Capsule())
                        Text(post.memoryTimeText)
                            .font(.caption)
                            .foregroundStyle(.white.opacity(0.78))
                    }
                }
                .foregroundStyle(.white)
                .padding(.leading, 18)
                .padding(.trailing, 88)
                .padding(.bottom, 24)
                .frame(width: proxy.size.width, height: proxy.size.height, alignment: .leading)

                VStack(spacing: 20) {
                    Button {
                        trackSecondaryEvent("creator_profile_visit")
                        onAvatar()
                    } label: {
                        Circle()
                            .fill(.white.opacity(0.22))
                            .frame(width: 50, height: 50)
                            .overlay { Text(String(post.user.nickname.prefix(1))).font(.headline) }
                            .overlay { Circle().stroke(.white, lineWidth: 2) }
                    }
                    InteractionButton(icon: liked ? "heart.fill" : "heart", value: likeCount, tint: liked ? .red : .white) {
                        Task { await toggleLike() }
                    }
                    InteractionButton(icon: "bubble.right.fill", value: post.commentCount, action: onComments)
                    InteractionButton(icon: "arrowshape.turn.up.right.fill", value: post.shareCount, action: onShare)
                }
                .foregroundStyle(.white)
                .padding(.trailing, 10)
                .padding(.bottom, 76)
                .frame(width: proxy.size.width, height: proxy.size.height, alignment: .bottomTrailing)
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
            .clipped()
        }
        .background(.black)
        .contextMenu {
            Button(role: .destructive) {
                trackSecondaryEvent("not_interested")
                onNotInterested()
            } label: {
                Label("不感兴趣", systemImage: "hand.thumbsdown")
            }
        }
        .onAppear { trackAppearance() }
        .onDisappear { trackExit() }
    }

    @MainActor
    private func toggleLike() async {
        guard let token = session.accessToken, !isTogglingLike else { return }
        let previousLiked = liked
        let previousCount = likeCount
        liked.toggle()
        likeCount = max(0, likeCount + (liked ? 1 : -1))
        isTogglingLike = true
        defer { isTogglingLike = false }
        do {
            let result = try await APIClient.shared.toggleLike(token: token, postId: post.id)
            liked = result.liked
            likeCount = result.likeCount
        } catch {
            liked = previousLiked
            likeCount = previousCount
        }
    }

    private func trackAppearance() {
        appearedAt = Date()
        guard !didTrackImpression, let token = session.accessToken else { return }
        didTrackImpression = true
        let recommendation = post.recommendation
        Task {
            try? await APIClient.shared.trackFeedEvent(
                token: token,
                postId: post.id,
                eventType: "impression",
                recommendation: recommendation,
                metadata: ["renderedPosition": feedPosition]
            )
            if post.mediaAssets.first?.mediaType == "video" {
                try? await APIClient.shared.trackFeedEvent(
                    token: token,
                    postId: post.id,
                    eventType: "video_start",
                    recommendation: recommendation
                )
            }
        }
    }

    private func trackExit() {
        guard let appearedAt, let token = session.accessToken else { return }
        self.appearedAt = nil
        let watchTimeMs = max(0, Int(Date().timeIntervalSince(appearedAt) * 1_000))
        let mediaDurationMs = post.mediaAssets.first?.duration.map { $0 * 1_000 }
        let watchRatio = mediaDurationMs.map { min(20, Double(watchTimeMs) / Double(max(1, $0))) }
        let eventType = watchTimeMs < 1_500 ? "rapid_skip" : watchTimeMs < 5_000 ? "skip" : "exit"
        Task {
            try? await APIClient.shared.trackFeedEvent(
                token: token,
                postId: post.id,
                eventType: eventType,
                durationMs: watchTimeMs,
                recommendation: post.recommendation,
                watchTimeMs: watchTimeMs,
                mediaDurationMs: mediaDurationMs,
                watchRatio: watchRatio
            )
            if let watchRatio, watchRatio >= 0.9 {
                try? await APIClient.shared.trackFeedEvent(
                    token: token,
                    postId: post.id,
                    eventType: "view_complete",
                    recommendation: post.recommendation,
                    watchTimeMs: watchTimeMs,
                    mediaDurationMs: mediaDurationMs,
                    watchRatio: watchRatio
                )
            }
        }
    }

    private func trackSecondaryEvent(_ eventType: String) {
        guard let token = session.accessToken else { return }
        Task {
            try? await APIClient.shared.trackFeedEvent(
                token: token,
                postId: post.id,
                eventType: eventType,
                recommendation: post.recommendation
            )
        }
    }
}

private struct FeedMediaView: View {
    let media: PostMedia?
    @State private var player: AVQueuePlayer?
    @State private var looper: AVPlayerLooper?

    var body: some View {
        Group {
            if media?.mediaType == "video", let url = APIClient.mediaURL(for: media?.hlsUrl ?? media?.originalUrl) {
                VideoPlayer(player: player)
                    .onAppear {
                        guard player == nil else { player?.play(); return }
                        let queue = AVQueuePlayer()
                        looper = AVPlayerLooper(player: queue, templateItem: AVPlayerItem(url: url))
                        player = queue
                        queue.isMuted = true
                        queue.play()
                    }
                    .onDisappear { player?.pause() }
                    .overlay(alignment: .topLeading) {
                        Label("视频", systemImage: "play.fill")
                            .font(.caption.bold()).padding(8).background(.black.opacity(0.45), in: Capsule()).foregroundStyle(.white).padding(12)
                    }
            } else {
                AsyncImage(url: media?.displayURL) { phase in
                    if let image = phase.image { image.resizable().scaledToFill() }
                    else { LinearGradient(colors: [.teal, .black], startPoint: .top, endPoint: .bottom).overlay { ProgressView().tint(.white) } }
                }
            }
        }
    }
}

private struct InteractionButton: View {
    let icon: String
    let value: Int
    var tint: Color = .white
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 3) {
                Image(systemName: icon).font(.title2)
                Text(value.compactSocialCount).font(.caption2.bold())
            }
            .foregroundStyle(tint)
            .frame(width: 50)
        }
        .buttonStyle(.plain)
    }
}

private struct NearbyPostMap: View {
    let posts: [PostSummary]
    let onSelect: (PostSummary) -> Void

    var body: some View {
        Map(initialPosition: .region(Self.region(for: posts))) {
            ForEach(posts) { post in
                if let latitude = post.latitude?.value, let longitude = post.longitude?.value {
                    Annotation(post.place?.name ?? "附近内容", coordinate: CLLocationCoordinate2D(latitude: latitude, longitude: longitude)) {
                        Button { onSelect(post) } label: {
                            AsyncImage(url: post.mediaAssets.first?.displayURL) { phase in
                                if let image = phase.image { image.resizable().scaledToFill() }
                                else { Color.teal.overlay { Image(systemName: "photo").foregroundStyle(.white) } }
                            }
                            .frame(width: 52, height: 52)
                            .clipShape(Circle())
                            .overlay { Circle().stroke(.white, lineWidth: 3) }
                            .shadow(radius: 4, y: 2)
                        }
                    }
                }
            }
        }
        .mapStyle(.standard(elevation: .realistic))
        .ignoresSafeArea(edges: .bottom)
    }

    private static func region(for posts: [PostSummary]) -> MKCoordinateRegion {
        let coordinates = posts.compactMap { post -> CLLocationCoordinate2D? in
            guard let lat = post.latitude?.value, let lon = post.longitude?.value else { return nil }
            return CLLocationCoordinate2D(latitude: lat, longitude: lon)
        }
        guard !coordinates.isEmpty else {
            return MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: 31.2304, longitude: 121.4737), span: .init(latitudeDelta: 8, longitudeDelta: 8))
        }
        let lats = coordinates.map(\.latitude), lons = coordinates.map(\.longitude)
        let fittedSpan = MKCoordinateSpan(
            latitudeDelta: max(0.2, ((lats.max() ?? 0) - (lats.min() ?? 0)) * 1.62),
            longitudeDelta: max(0.2, ((lons.max() ?? 0) - (lons.min() ?? 0)) * 1.45)
        )
        return MKCoordinateRegion(
            center: .init(
                latitude: ((lats.min() ?? 0) + (lats.max() ?? 0)) / 2 - fittedSpan.latitudeDelta * 0.16,
                longitude: ((lons.min() ?? 0) + (lons.max() ?? 0)) / 2
            ),
            span: fittedSpan
        )
    }
}

private struct TravelDiscoveryView: View {
    let posts: [PostSummary]
    let onPost: (PostSummary) -> Void
    let onUser: (PostUser) -> Void
    @StateObject private var locationManager = LocationManager()
    @State private var selectedStory: FeedTravelStory?
    @State private var cameraPosition: MapCameraPosition = .region(FeedTravelStory.defaultRegion)
    @State private var showsGlobe = true
    @State private var usesSatelliteMap = true
    @State private var shouldFocusOnCurrentLocation = false

    private var stories: [FeedTravelStory] {
        FeedTravelStory.makeStories(from: posts)
    }

    private var activeStory: FeedTravelStory? {
        selectedStory ?? stories.first
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            ZStack(alignment: .topTrailing) {
                if showsGlobe {
                    TravelGlobeMap(
                        stories: stories,
                        cameraPosition: $cameraPosition,
                        onPost: onPost
                    )
                } else if let activeStory {
                    TravelStoryMap(
                        story: activeStory,
                        cameraPosition: $cameraPosition,
                        usesSatelliteMap: usesSatelliteMap,
                        onPost: onPost
                    )
                } else {
                    ContentUnavailableView("还没有旅行故事", systemImage: "point.topleft.down.curvedto.point.bottomright.up")
                        .foregroundStyle(.white)
                }

                if activeStory != nil {
                    travelMapControls
                }
            }

            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Label(showsGlobe ? "旅行地球" : (activeStory?.title ?? "旅行"), systemImage: showsGlobe ? "globe.asia.australia.fill" : "point.topleft.down.curvedto.point.bottomright.up")
                        .font(.headline)
                        .lineLimit(1)
                    Spacer()
                    Text(showsGlobe ? "\(stories.count) 条路线 · \(stories.reduce(0) { $0 + $1.posts.count }) 个节点" : (activeStory.map { "\($0.posts.count) 段 · \($0.distanceKm) km" } ?? "路线里的照片/视频可点开"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(stories) { story in
                            Button {
                                selectedStory = story
                                showsGlobe = false
                                focus(on: story)
                            } label: {
                                FeedTravelStoryCard(story: story, isSelected: story.id == activeStory?.id)
                            }
                            .buttonStyle(.plain)
                            .contextMenu {
                                Button("看作者主页", systemImage: "person.crop.circle") {
                                    onUser(story.user)
                                }
                            }
                        }
                    }
                    .padding(.bottom, 2)
                }
            }
            .padding(14)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            .padding(.horizontal, 12)
            .padding(.bottom, 12)
        }
        .background(.black)
        .onAppear {
            if showsGlobe {
                focusGlobe(animated: false)
            } else if let activeStory {
                focus(on: activeStory, animated: false)
            }
        }
        .onChange(of: posts.map(\.id)) { _, _ in
            if showsGlobe {
                focusGlobe(animated: false)
            } else if let activeStory {
                focus(on: activeStory, animated: false)
            }
        }
        .onChange(of: locationManager.location) { _, location in
            guard shouldFocusOnCurrentLocation, let coordinate = location?.coordinate else { return }
            shouldFocusOnCurrentLocation = false
            showsGlobe = false
            withAnimation(.easeInOut(duration: 0.5)) {
                cameraPosition = .region(.init(center: coordinate, span: .init(latitudeDelta: 0.16, longitudeDelta: 0.16)))
            }
        }
    }

    private var travelMapControls: some View {
        VStack(spacing: 0) {
            Button {
                if showsGlobe {
                    showsGlobe = false
                    if let activeStory { focus(on: activeStory) }
                } else {
                    usesSatelliteMap.toggle()
                }
            } label: {
                Image(systemName: showsGlobe ? "map.fill" : (usesSatelliteMap ? "map.fill" : "square.3.layers.3d"))
            }
            .accessibilityLabel(showsGlobe ? "切换路线地图" : (usesSatelliteMap ? "切换标准地图" : "切换卫星地图"))

            Divider().padding(.horizontal, 9)

            Button {
                showsGlobe = false
                shouldFocusOnCurrentLocation = true
                locationManager.requestLocation()
                if let coordinate = locationManager.location?.coordinate {
                    shouldFocusOnCurrentLocation = false
                    withAnimation(.easeInOut(duration: 0.5)) {
                        cameraPosition = .region(.init(center: coordinate, span: .init(latitudeDelta: 0.16, longitudeDelta: 0.16)))
                    }
                }
            } label: {
                Image(systemName: "location.fill")
            }
            .accessibilityLabel("定位到当前位置")

            Divider().padding(.horizontal, 9)

            Button {
                showsGlobe = true
                focusGlobe()
            } label: {
                Image(systemName: "globe.asia.australia.fill")
            }
            .accessibilityLabel("查看旅行地球")
        }
        .font(.title3)
        .foregroundStyle(.primary)
        .frame(width: 48)
        .background(.ultraThinMaterial, in: Capsule())
        .padding(.top, 96)
        .padding(.trailing, 12)
    }

    private func focus(on story: FeedTravelStory, animated: Bool = true) {
        let update = {
            cameraPosition = .region(story.region)
        }
        if animated {
            withAnimation(.easeInOut(duration: 0.55), update)
        } else {
            update()
        }
    }

    private func focusGlobe(animated: Bool = true) {
        let coordinates = stories.flatMap(\.coordinates)
        guard !coordinates.isEmpty else { return }
        let latitudes = coordinates.map(\.latitude)
        let longitudes = coordinates.map(\.longitude)
        let center = CLLocationCoordinate2D(
            latitude: ((latitudes.min() ?? 0) + (latitudes.max() ?? 0)) / 2,
            longitude: longitudes.reduce(0, +) / Double(longitudes.count)
        )
        let update = {
            cameraPosition = .camera(MapCamera(centerCoordinate: center, distance: 62_000_000, heading: 0, pitch: 0))
        }
        if animated {
            withAnimation(.easeInOut(duration: 0.55), update)
        } else {
            update()
        }
    }
}

private struct TravelGlobeMap: View {
    let stories: [FeedTravelStory]
    @Binding var cameraPosition: MapCameraPosition
    let onPost: (PostSummary) -> Void

    private var nodes: [TravelGlobeNode] {
        stories.flatMap { story in
            story.posts.enumerated().compactMap { index, post in
                guard post.feedCoordinate != nil else { return nil }
                return TravelGlobeNode(index: index + 1, post: post)
            }
        }
    }

    var body: some View {
        Map(position: $cameraPosition, interactionModes: .all) {
            ForEach(nodes) { node in
                Annotation(node.post.place?.name ?? "旅行节点", coordinate: node.coordinate, anchor: .center) {
                    Button { onPost(node.post) } label: {
                        FeedTravelMarker(index: node.index, post: node.post)
                            .scaleEffect(0.74)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .mapStyle(.hybrid(elevation: .realistic))
        .saturation(1.14)
        .contrast(1.04)
        .ignoresSafeArea(edges: .bottom)
    }
}

private struct TravelGlobeNode: Identifiable {
    let index: Int
    let post: PostSummary
    var id: UUID { post.id }
    var coordinate: CLLocationCoordinate2D { post.feedCoordinate ?? .init(latitude: 0, longitude: 0) }
}

private struct TravelStoryMap: View {
    let story: FeedTravelStory
    @Binding var cameraPosition: MapCameraPosition
    let usesSatelliteMap: Bool
    let onPost: (PostSummary) -> Void

    var body: some View {
        Map(position: $cameraPosition) {
            MapPolyline(coordinates: story.coordinates)
                .stroke(.white.opacity(0.74), style: StrokeStyle(lineWidth: 2.4, lineCap: .round, lineJoin: .round))
            ForEach(Array(story.posts.enumerated()), id: \.element.id) { index, post in
                if let coordinate = post.feedCoordinate {
                    Annotation(post.place?.name ?? "旅行节点", coordinate: coordinate, anchor: .center) {
                        Button { onPost(post) } label: {
                            FeedTravelMarker(index: index + 1, post: post)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .mapStyle(usesSatelliteMap ? .imagery(elevation: .flat) : .standard(elevation: .realistic))
        .ignoresSafeArea(edges: .bottom)
    }
}

private struct FeedTravelMarker: View {
    let index: Int
    let post: PostSummary

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            AsyncImage(url: post.mediaAssets.first?.displayURL) { phase in
                if let image = phase.image { image.resizable().scaledToFill() }
                else { Color.teal.overlay { Image(systemName: "photo").foregroundStyle(.white) } }
            }
            .frame(width: 50, height: 50)
            .clipShape(Circle())
            .overlay { Circle().stroke(.white, lineWidth: 3) }
            .shadow(color: .black.opacity(0.32), radius: 5, y: 3)

            Text("\(index)")
                .font(.caption2.bold())
                .foregroundStyle(.white)
                .frame(width: 20, height: 20)
                .background(.black.opacity(0.62), in: Circle())
                .overlay { Circle().stroke(.white.opacity(0.85), lineWidth: 1) }
                .offset(x: 5, y: 4)
        }
    }
}

private struct FeedTravelStoryCard: View {
    let story: FeedTravelStory
    var isSelected = false

    var body: some View {
        HStack(spacing: 10) {
            AsyncImage(url: story.coverURL) { phase in
                if let image = phase.image { image.resizable().scaledToFill() }
                else { LinearGradient(colors: [.teal, .orange], startPoint: .topLeading, endPoint: .bottomTrailing) }
            }
            .frame(width: 58, height: 58)
            .clipShape(Circle())
            .overlay { Circle().stroke(.white.opacity(0.86), lineWidth: 2) }

            VStack(alignment: .leading, spacing: 4) {
                Text(story.title)
                    .font(.subheadline.bold())
                    .lineLimit(1)
                Text("@\(story.user.nickname)")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Text("\(story.posts.count) 段 · \(story.distanceKm) km")
                    .font(.caption2.bold())
                    .foregroundStyle(.teal)
            }
            .frame(width: 138, alignment: .leading)
        }
        .padding(8)
        .background(Color.white.opacity(0.76), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(isSelected ? Color.teal.opacity(0.95) : Color.clear, lineWidth: 2)
        }
    }
}

private struct FeedTravelStory: Identifiable {
    static let defaultRegion = MKCoordinateRegion(
        center: CLLocationCoordinate2D(latitude: 35.8, longitude: 104.2),
        span: .init(latitudeDelta: 34, longitudeDelta: 48)
    )

    let id: String
    let user: PostUser
    let title: String
    let posts: [PostSummary]

    var coordinates: [CLLocationCoordinate2D] { posts.compactMap(\.feedCoordinate) }
    var coverURL: URL? { posts.first?.mediaAssets.first?.displayURL }

    var region: MKCoordinateRegion {
        let coordinates = coordinates
        guard !coordinates.isEmpty else {
            return Self.defaultRegion
        }
        let latitudes = coordinates.map(\.latitude), longitudes = coordinates.map(\.longitude)
        let fittedSpan = MKCoordinateSpan(
            latitudeDelta: min(150, max(1.2, ((latitudes.max() ?? 0) - (latitudes.min() ?? 0)) * 1.65)),
            longitudeDelta: min(330, max(1.2, ((longitudes.max() ?? 0) - (longitudes.min() ?? 0)) * 1.45))
        )
        return MKCoordinateRegion(
            center: .init(
                latitude: ((latitudes.min() ?? 0) + (latitudes.max() ?? 0)) / 2 + fittedSpan.latitudeDelta * 0.14,
                longitude: ((longitudes.min() ?? 0) + (longitudes.max() ?? 0)) / 2
            ),
            span: fittedSpan
        )
    }

    var distanceKm: Int {
        let coordinates = coordinates
        guard coordinates.count > 1 else { return 0 }
        return Int(zip(coordinates, coordinates.dropFirst()).reduce(0.0) { total, pair in
            total + Self.distanceKm(from: pair.0, to: pair.1)
        }.rounded())
    }

    static func makeStories(from posts: [PostSummary]) -> [FeedTravelStory] {
        let mappable = posts
            .filter { $0.feedCoordinate != nil }
            .sorted { ($0.shotAt ?? $0.publishedAt ?? $0.createdAt) < ($1.shotAt ?? $1.publishedAt ?? $1.createdAt) }
        let grouped = Dictionary(grouping: mappable, by: { $0.user.id })
        return grouped.values.compactMap { group in
            guard group.count >= 2, let first = group.first else { return nil }
            let names = group.compactMap { $0.place?.province ?? $0.place?.city }.uniqued().prefix(2).joined(separator: " - ")
            return FeedTravelStory(
                id: first.user.id.uuidString,
                user: first.user,
                title: names.isEmpty ? "\(first.user.nickname) 的旅行" : names,
                posts: group
            )
        }
        .sorted { $0.posts.count > $1.posts.count }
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

private struct FollowingUpdatesList: View {
    let users: [SocialUser]
    let posts: [PostSummary]
    let onUser: (SocialUser) -> Void

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(users) { user in
                    let latest = posts.first { $0.user.id == user.id }
                    Button { onUser(user) } label: {
                        HStack(spacing: 13) {
                            Circle().fill(.teal.gradient).frame(width: 54, height: 54)
                                .overlay { Text(String(user.nickname.prefix(1))).font(.headline).foregroundStyle(.white) }
                            VStack(alignment: .leading, spacing: 4) {
                                Text(user.nickname).font(.headline)
                                Text(latest.map { "更新于 \($0.memoryTimeText)" } ?? "暂时没有新内容")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            if let latest {
                                AsyncImage(url: latest.mediaAssets.first?.displayURL) { phase in
                                    if let image = phase.image { image.resizable().scaledToFill() } else { Color.gray.opacity(0.2) }
                                }
                                .frame(width: 62, height: 62).clipShape(RoundedRectangle(cornerRadius: 10))
                            }
                            Image(systemName: "chevron.right").foregroundStyle(.tertiary)
                        }
                        .padding(15)
                        .background(Color.white)
                    }
                    .buttonStyle(.plain)
                    Divider().padding(.leading, 82)
                }
            }
        }
        .background(Color(red: 0.96, green: 0.95, blue: 0.92))
    }
}

struct CommentsSheet: View {
    @EnvironmentObject private var session: AppSession
    @Environment(\.dismiss) private var dismiss
    let post: PostSummary
    @State private var comments: [CommentItem] = []
    @State private var text = ""
    @State private var replyingTo: CommentItem?
    @State private var isSending = false
    @State private var profileUser: PostUser?
    @State private var reportNotice: String?
    @FocusState private var isInputFocused: Bool

    private var roots: [CommentItem] { comments.filter { $0.parentId == nil } }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Spacer()
                Text("\(comments.count) 条评论").font(.subheadline.bold())
                Spacer()
                Button { dismiss() } label: {
                    Image(systemName: "xmark").font(.headline).foregroundStyle(.primary)
                }
            }
            .padding(.horizontal, 18).padding(.vertical, 14)

            Divider()

            if comments.isEmpty {
                ContentUnavailableView("还没有评论", systemImage: "bubble.left", description: Text("说说你此刻看到这里的感受"))
                    .frame(maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 18) {
                        ForEach(roots) { comment in
                            CommentRow(comment: comment, isReply: false) {
                                beginReply(to: comment)
                            } onLike: {
                                Task { await toggleLike(comment) }
                            } onUser: {
                                profileUser = comment.user
                            } onReport: {
                                Task { await report(comment) }
                            }
                            ForEach(comments.filter { $0.parentId == comment.id }) { reply in
                                CommentRow(comment: reply, isReply: true) {
                                    beginReply(to: reply)
                                } onLike: {
                                    Task { await toggleLike(reply) }
                                } onUser: {
                                    profileUser = reply.user
                                } onReport: {
                                    Task { await report(reply) }
                                }
                                .padding(.leading, 46)
                            }
                        }
                    }
                    .padding(.horizontal, 16).padding(.vertical, 18)
                }
            }

            Divider()
            VStack(alignment: .leading, spacing: 7) {
                if let replyingTo {
                    HStack {
                        Text("回复 @\(replyingTo.user.nickname)").font(.caption).foregroundStyle(.secondary)
                        Spacer()
                        Button { self.replyingTo = nil } label: { Image(systemName: "xmark.circle.fill") }
                            .foregroundStyle(.secondary)
                    }
                }
                HStack(spacing: 10) {
                    Circle().fill(.teal.gradient).frame(width: 34, height: 34)
                        .overlay { Text(String(session.user?.nickname.prefix(1) ?? "H")).foregroundStyle(.white) }
                    HStack {
                        TextField(replyingTo == nil ? "留下你的评论…" : "回复 \(replyingTo?.user.nickname ?? "")", text: $text, axis: .vertical)
                            .lineLimit(1...4)
                            .focused($isInputFocused)
                        Button { text += " @" } label: { Text("@").font(.title3.bold()) }
                        Button { text += "🙂" } label: { Image(systemName: "face.smiling") }
                    }
                    .padding(.horizontal, 13).padding(.vertical, 9)
                    .background(Color(.secondarySystemBackground), in: Capsule())
                    Button { Task { await send() } } label: {
                        if isSending { ProgressView() } else { Image(systemName: "arrow.up.circle.fill").font(.title) }
                    }
                    .tint(.teal)
                    .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isSending)
                }
            }
            .padding(.horizontal, 14).padding(.vertical, 10)
            .background(.bar)
        }
        .background(Color(.systemBackground))
        .presentationDetents([.fraction(0.72), .large])
        .presentationDragIndicator(.visible)
        .task { await reload() }
        .sheet(item: $profileUser) { PublicProfileSheet(userId: $0.id).environmentObject(session) }
        .alert("评论操作", isPresented: Binding(get: { reportNotice != nil }, set: { if !$0 { reportNotice = nil } })) {
            Button("知道了") {}
        } message: { Text(reportNotice ?? "") }
    }

    @MainActor
    private func reload() async {
        comments = (try? await APIClient.shared.comments(postId: post.id, token: session.accessToken)) ?? []
    }

    private func beginReply(to comment: CommentItem) {
        replyingTo = comment
        isInputFocused = true
    }

    @MainActor
    private func send() async {
        guard let token = session.accessToken else { return }
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { return }
        isSending = true
        defer { isSending = false }
        if let comment = try? await APIClient.shared.addComment(
            token: token,
            postId: post.id,
            text: value,
            parentId: replyingTo?.parentId ?? replyingTo?.id
        ) {
            comments.append(comment)
            text = ""
            replyingTo = nil
        }
    }

    @MainActor
    private func toggleLike(_ comment: CommentItem) async {
        guard let token = session.accessToken else { return }
        let oldLiked = comment.liked
        let oldCount = comment.likeCount
        updateComment(comment.id, liked: !oldLiked, likeCount: max(0, oldCount + (oldLiked ? -1 : 1)))
        do {
            let result = try await APIClient.shared.toggleCommentLike(token: token, commentId: comment.id)
            updateComment(comment.id, liked: result.liked, likeCount: result.likeCount)
        } catch {
            updateComment(comment.id, liked: oldLiked, likeCount: oldCount)
        }
    }

    private func updateComment(_ id: UUID, liked: Bool, likeCount: Int) {
        comments = comments.map { comment in
            guard comment.id == id else { return comment }
            return CommentItem(
                id: comment.id,
                text: comment.text,
                createdAt: comment.createdAt,
                parentId: comment.parentId,
                likeCount: likeCount,
                liked: liked,
                user: comment.user,
                parent: comment.parent
            )
        }
    }

    @MainActor private func report(_ comment: CommentItem) async {
        guard let token = session.accessToken else { return }
        do {
            try await APIClient.shared.report(token: token, targetType: "comment", targetId: comment.id, reason: "不当评论")
            reportNotice = "举报已提交，我们会尽快处理。"
        } catch { reportNotice = error.localizedDescription }
    }
}

private struct CommentRow: View {
    let comment: CommentItem
    let isReply: Bool
    let onReply: () -> Void
    let onLike: () -> Void
    let onUser: () -> Void
    let onReport: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Button(action: onUser) {
                AsyncImage(url: APIClient.mediaURL(for: comment.user.avatarUrl)) { phase in
                    if let image = phase.image { image.resizable().scaledToFill() }
                    else { Circle().fill(.teal.gradient).overlay { Text(String(comment.user.nickname.prefix(1))).foregroundStyle(.white) } }
                }
                .frame(width: isReply ? 30 : 38, height: isReply ? 30 : 38).clipShape(Circle())
            }.buttonStyle(.plain)

            Button(action: onReply) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(comment.user.nickname).font(.subheadline).foregroundStyle(.secondary)
                    Group {
                        if let parent = comment.parent {
                            Text("回复 ")
                            + Text("@\(parent.user.nickname) ").foregroundColor(.teal)
                            + Text(comment.text)
                        } else {
                            Text(comment.text)
                        }
                    }
                    .font(.body).foregroundStyle(.primary)
                    .multilineTextAlignment(.leading)
                    Text("\(comment.createdAt.shortMemoryDate)  ·  回复")
                        .font(.caption2).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(.plain)

            Button(action: onLike) {
                VStack(spacing: 3) {
                    Image(systemName: comment.liked ? "heart.fill" : "heart")
                        .foregroundStyle(comment.liked ? .red : .secondary)
                    if comment.likeCount > 0 { Text("\(comment.likeCount)").font(.caption2).foregroundStyle(.secondary) }
                }
                .frame(width: 34)
            }
            .buttonStyle(.plain)
            Menu {
                Button("访问主页", systemImage: "person.crop.circle", action: onUser)
                Button("举报评论", systemImage: "exclamationmark.bubble", role: .destructive, action: onReport)
            } label: { Image(systemName: "ellipsis").foregroundStyle(.secondary).frame(width: 24, height: 30) }
        }
    }
}

struct ShareToChatSheet: View {
    @EnvironmentObject private var session: AppSession
    @Environment(\.dismiss) private var dismiss
    let post: PostSummary
    @State private var conversations: [ConversationSummary] = []
    @State private var sentConversation: UUID?

    var body: some View {
        NavigationStack {
            List(conversations) { conversation in
                let person = conversation.participants.first
                Button {
                    Task { await send(to: conversation.id) }
                } label: {
                    HStack {
                        Circle().fill(.orange.gradient).frame(width: 44, height: 44)
                            .overlay { Text(String(person?.nickname.prefix(1) ?? "H")).foregroundStyle(.white) }
                        Text(person?.nickname ?? "Here 好友")
                        Spacer()
                        Image(systemName: sentConversation == conversation.id ? "checkmark.circle.fill" : "paperplane")
                            .foregroundStyle(.teal)
                    }
                }
            }
            .navigationTitle("分享给朋友")
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("完成") { dismiss() } } }
            .task {
                guard let token = session.accessToken else { return }
                conversations = (try? await APIClient.shared.conversations(token: token)) ?? []
            }
        }
        .presentationDetents([.medium, .large])
    }

    @MainActor private func send(to conversationId: UUID) async {
        guard let token = session.accessToken else { return }
        if (try? await APIClient.shared.sendMessage(token: token, conversationId: conversationId, text: "分享一段地点回忆给你", postId: post.id)) != nil {
            sentConversation = conversationId
        }
    }
}

struct PublicProfileSheet: View {
    @EnvironmentObject private var session: AppSession
    @Environment(\.dismiss) private var dismiss
    let userId: UUID
    @State private var profile: PublicProfile?
    @State private var selectedPost: PostSummary?
    @State private var conversation: ConversationSummary?
    @State private var notice: String?

    var body: some View {
        NavigationStack {
            ZStack(alignment: .top) {
                if let profile {
                    PublicMemoryMap(posts: profile.posts) { post in
                        selectedPost = post
                    }
                        .ignoresSafeArea(edges: .bottom)
                    VStack(alignment: .leading, spacing: 12) {
                        HStack(alignment: .top, spacing: 14) {
                            AsyncImage(url: APIClient.mediaURL(for: profile.user.avatarUrl)) { phase in
                                if let image = phase.image { image.resizable().scaledToFill() }
                                else { Circle().fill(.teal.gradient).overlay { Text(String(profile.user.nickname.prefix(1))).font(.title2).foregroundStyle(.white) } }
                            }
                            .frame(width: 64, height: 64)
                            .clipShape(Circle())

                            VStack(alignment: .leading, spacing: 5) {
                                Text(profile.user.nickname).font(.headline).lineLimit(1)
                                Text("ID \(profile.user.hereId ?? "未设置")").font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                                Text(profile.user.bio ?? "公开的此刻与回忆").font(.caption).lineLimit(2)
                                if let interests = profile.user.interests, !interests.isEmpty {
                                    Text(interests.prefix(3).joined(separator: " · ")).font(.caption2).foregroundStyle(.teal).lineLimit(1)
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }

                        HStack(spacing: 0) {
                            profileMetric(profile.stats.followers, "粉丝")
                            profileMetric(profile.posts.count, "地点")
                            profileMetric(profile.stats.likes, "获赞")
                        }

                        if userId != session.user?.id {
                            HStack(spacing: 10) {
                                Button(profile.isFollowing ? "已关注" : "关注") { Task { await follow() } }
                                    .buttonStyle(.borderedProminent).tint(.teal)
                                Button("私信") { Task { await openChat() } }
                                    .buttonStyle(.bordered).tint(.teal)
                            }
                            .controlSize(.small)
                        }
                    }
                    .padding(14)
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                    .padding(12)
                } else {
                    ProgressView().padding(60)
                }
            }
            .navigationTitle("公开人生地图")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Menu {
                        Button("举报用户", systemImage: "exclamationmark.bubble") { Task { await report() } }
                        Button("拉黑用户", systemImage: "person.crop.circle.badge.xmark", role: .destructive) { Task { await block() } }
                    } label: { Image(systemName: "ellipsis") }
                }
                ToolbarItem(placement: .confirmationAction) { Button("完成") { dismiss() } }
            }
            .task { await load() }
            .fullScreenCover(item: $selectedPost) { post in
                PostDetailView(post: post)
                    .environmentObject(session)
            }
            .sheet(item: $conversation) { conversation in
                NavigationStack {
                    ChatView(conversation: conversation)
                        .environmentObject(session)
                }
            }
            .alert("提示", isPresented: Binding(get: { notice != nil }, set: { if !$0 { notice = nil } })) {
                Button("知道了") { notice = nil }
            } message: { Text(notice ?? "") }
        }
    }

    private func profileMetric(_ value: Int, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(value.compactSocialCount).font(.caption.bold()).lineLimit(1)
            Text(label).font(.caption2).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @MainActor private func load() async {
        guard let token = session.accessToken else { return }
        profile = try? await APIClient.shared.publicProfile(token: token, userId: userId)
    }

    @MainActor private func follow() async {
        guard let token = session.accessToken else { return }
        _ = try? await APIClient.shared.toggleFollow(token: token, userId: userId)
        await load()
    }

    @MainActor private func openChat() async {
        guard let token = session.accessToken, let user = profile?.user else { return }
        do {
            let id = try await APIClient.shared.directConversation(token: token, userId: userId)
            conversation = ConversationSummary(
                id: id,
                participants: [user],
                lastMessage: nil,
                unreadCount: 0,
                updatedAt: ISO8601DateFormatter().string(from: Date())
            )
        } catch {
            notice = error.localizedDescription
        }
    }

    @MainActor private func report() async {
        guard let token = session.accessToken else { return }
        if (try? await APIClient.shared.report(token: token, targetType: "user", targetId: userId, reason: "不当内容或行为")) != nil {
            notice = "举报已提交，平台会进入审核流程。"
        }
    }

    @MainActor private func block() async {
        guard let token = session.accessToken else { return }
        if (try? await APIClient.shared.toggleBlock(token: token, userId: userId)) == true {
            notice = "已拉黑，对方内容和私信将不再出现。"
        }
    }
}

private struct PublicMemoryMap: View {
    let posts: [PostSummary]
    let onOpenPost: (PostSummary) -> Void

    var body: some View {
        Map(initialPosition: .region(region)) {
            MapPolyline(coordinates: routeCoordinates)
                .stroke(.teal.opacity(0.72), style: StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round))
            ForEach(posts) { post in
                if let latitude = post.latitude?.value, let longitude = post.longitude?.value {
                    Annotation(post.place?.name ?? "公开回忆", coordinate: .init(latitude: latitude, longitude: longitude)) {
                        Button { onOpenPost(post) } label: {
                            AsyncImage(url: post.mediaAssets.first?.displayURL) { phase in
                                if let image = phase.image { image.resizable().scaledToFill() }
                                else { Color.teal.overlay { Image(systemName: "photo").foregroundStyle(.white) } }
                            }
                            .frame(width: 52, height: 52)
                            .clipShape(Circle())
                            .overlay { Circle().stroke(.white, lineWidth: 3) }
                            .overlay(alignment: .bottomLeading) {
                                if post.mediaAssets.first?.mediaType == "video" {
                                    Image(systemName: "play.fill").font(.caption2.bold()).foregroundStyle(.white).padding(5)
                                }
                            }
                            .shadow(radius: 4, y: 2)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .mapStyle(.standard(elevation: .realistic))
    }

    private var routeCoordinates: [CLLocationCoordinate2D] {
        posts
            .sorted { ($0.shotAt ?? $0.publishedAt ?? $0.createdAt) < ($1.shotAt ?? $1.publishedAt ?? $1.createdAt) }
            .compactMap { post in
                guard let latitude = post.latitude?.value, let longitude = post.longitude?.value else { return nil }
                return CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
            }
    }

    private var region: MKCoordinateRegion {
        let coordinates = posts.compactMap { post -> CLLocationCoordinate2D? in
            guard let latitude = post.latitude?.value, let longitude = post.longitude?.value else { return nil }
            return .init(latitude: latitude, longitude: longitude)
        }
        guard !coordinates.isEmpty else {
            return .init(center: .init(latitude: 35.8, longitude: 104.2), span: .init(latitudeDelta: 34, longitudeDelta: 48))
        }
        let latitudes = coordinates.map(\.latitude), longitudes = coordinates.map(\.longitude)
        return .init(
            center: .init(
                latitude: ((latitudes.min() ?? 0) + (latitudes.max() ?? 0)) / 2,
                longitude: ((longitudes.min() ?? 0) + (longitudes.max() ?? 0)) / 2
            ),
            span: .init(
                latitudeDelta: max(2, ((latitudes.max() ?? 0) - (latitudes.min() ?? 0)) * 1.5),
                longitudeDelta: max(2, ((longitudes.max() ?? 0) - (longitudes.min() ?? 0)) * 1.5)
            )
        )
    }
}

private struct ProfileMetric: View {
    let value: Int
    let label: String
    var body: some View { VStack { Text(value.compactSocialCount).font(.headline); Text(label).font(.caption).foregroundStyle(.secondary) }.frame(maxWidth: .infinity) }
}

struct PostDetailView: View {
    @EnvironmentObject private var session: AppSession
    @EnvironmentObject private var events: AppEventCenter
    @Environment(\.dismiss) private var dismiss
    let post: PostSummary
    @State private var commentsPost: PostSummary?
    @State private var profileUser: PostUser?
    @State private var sharePost: PostSummary?
    @State private var locationSelection: LocationSelection?
    @State private var notice: String?
    @State private var isDeleting = false
    @State private var showsDeleteConfirmation = false
    var body: some View {
        ZStack(alignment: .topTrailing) {
            ImmersivePostView(
                post: post,
                feedPosition: post.recommendation?.position ?? 0,
                onAvatar: { profileUser = post.user },
                onComments: { commentsPost = post },
                onShare: { sharePost = post },
                onLocation: { locationSelection = LocationSelection(post: post) },
                onNotInterested: { dismiss() }
            )
            Button { dismiss() } label: { Image(systemName: "xmark").padding().background(.ultraThinMaterial, in: Circle()) }
                .padding()
            if post.user.id == session.user?.id {
                VStack {
                    HStack {
                        ownerMenu
                        Spacer()
                    }
                    .padding()
                    Spacer()
                }
            }
        }
        .background(.black)
        .sheet(item: $commentsPost) { CommentsSheet(post: $0).environmentObject(session) }
        .sheet(item: $profileUser) { PublicProfileSheet(userId: $0.id).environmentObject(session) }
        .sheet(item: $sharePost) { ShareToChatSheet(post: $0).environmentObject(session) }
        .sheet(item: $locationSelection) { LocationDetailView(location: $0).environmentObject(session) }
        .alert("内容操作", isPresented: Binding(get: { notice != nil }, set: { if !$0 { notice = nil } })) {
            Button("知道了") {}
        } message: { Text(notice ?? "") }
        .confirmationDialog("确认删除这条地点记忆？", isPresented: $showsDeleteConfirmation, titleVisibility: .visible) {
            Button("删除，地图和地点页同步移除", role: .destructive) {
                Task { await deletePost() }
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("删除成功后，这条内容会从地图、地点详情、附近流和你的个人时间轴中移除。")
        }
    }

    private var ownerMenu: some View {
        Menu {
            Button("改为仅自己可见", systemImage: "lock.fill") {
                Task { await updatePrivacy("private") }
            }
            Button("改为好友可见", systemImage: "person.2.fill") {
                Task { await updatePrivacy("friends") }
            }
            Button("提交公开审核", systemImage: "globe.asia.australia.fill") {
                Task { await updatePrivacy("public") }
            }
            Button("删除内容", systemImage: "trash", role: .destructive) {
                showsDeleteConfirmation = true
            }
        } label: {
            Image(systemName: "ellipsis")
                .padding()
                .background(.ultraThinMaterial, in: Circle())
        }
        .accessibilityIdentifier("post.owner.menu")
    }

    @MainActor private func updatePrivacy(_ visibility: String) async {
        guard let token = session.accessToken else { return }
        do {
            _ = try await APIClient.shared.updatePostPrivacy(
                token: token,
                postId: post.id,
                visibility: visibility,
                locationVisibilityMode: post.locationVisibilityMode ?? "precise"
            )
            events.notifyContentChanged()
            notice = visibility == "public" ? "已提交公开审核，通过后会出现在地点页和附近流。" : "隐私状态已更新。"
        } catch {
            notice = error.localizedDescription
        }
    }

    @MainActor private func deletePost() async {
        guard let token = session.accessToken, !isDeleting else { return }
        isDeleting = true
        defer { isDeleting = false }
        do {
            try await APIClient.shared.deletePost(token: token, postId: post.id)
            events.notifyContentChanged()
            dismiss()
        } catch {
            notice = error.localizedDescription
        }
    }
}

extension PostMedia {
    var displayURL: URL? { APIClient.mediaURL(for: thumbnailUrl ?? originalUrl) }
}

extension PostSummary {
    var feedCoordinate: CLLocationCoordinate2D? {
        guard let latitude = latitude?.value, let longitude = longitude?.value else { return nil }
        return CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }

    var memoryTimeText: String {
        let raw = shotAt ?? publishedAt ?? createdAt
        return raw.memoryDateText
    }

    var memoryKindLabel: String {
        let raw = shotAt ?? publishedAt ?? createdAt
        return raw.isRecentMemory ? "此刻" : "回忆"
    }

    var memoryKindIcon: String {
        memoryKindLabel == "此刻" ? "sparkles" : "clock.arrow.circlepath"
    }
}

private extension String {
    var memoryDateText: String {
        let parser = ISO8601DateFormatter()
        parser.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        guard let date = parser.date(from: self) else { return "此刻" }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_Hans_CN")
        formatter.dateFormat = Calendar.current.isDateInToday(date) ? "今天 HH:mm" : "yyyy年M月d日"
        return formatter.string(from: date)
    }
    var isRecentMemory: Bool {
        let parser = ISO8601DateFormatter()
        parser.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        guard let date = parser.date(from: self) else { return false }
        return abs(date.timeIntervalSinceNow) <= 86_400
    }
    var shortMemoryDate: String { memoryDateText }
}

private extension Int {
    var compactSocialCount: String {
        self >= 10_000 ? String(format: "%.1f万", Double(self) / 10_000).replacingOccurrences(of: ".0", with: "") : "\(self)"
    }
}

private extension Sequence where Element: Hashable {
    func uniqued() -> [Element] {
        var seen = Set<Element>()
        return filter { seen.insert($0).inserted }
    }
}
