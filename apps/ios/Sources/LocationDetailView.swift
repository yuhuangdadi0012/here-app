import MapKit
import SwiftUI

struct LocationSelection: Identifiable {
    let id: String
    let name: String
    let subtitle: String
    let coordinate: CLLocationCoordinate2D
    let posts: [PostSummary]

    init?(post: PostSummary, relatedPosts: [PostSummary] = []) {
        guard let place = post.place, let latitude = post.latitude?.value, let longitude = post.longitude?.value else { return nil }
        id = place.id.uuidString; name = place.name
        subtitle = [place.province, place.city, place.district].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
        coordinate = .init(latitude: latitude, longitude: longitude)
        let matches = relatedPosts.filter { $0.place?.id == place.id }
        posts = matches.isEmpty ? [post] : matches
    }

    init?(place: Place, posts: [PostSummary]) {
        guard let latitude = place.latitude?.value, let longitude = place.longitude?.value else { return nil }
        id = place.id.uuidString; name = place.name; subtitle = place.subtitle
        coordinate = .init(latitude: latitude, longitude: longitude)
        self.posts = posts.filter { $0.place?.id == place.id }
    }
}

struct LocationDetailView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var session: AppSession
    @EnvironmentObject private var events: AppEventCenter
    let location: LocationSelection
    @State private var posts: [PostSummary]
    @State private var selectedPost: PostSummary?
    @State private var position: MapCameraPosition
    @State private var query = ""
    @State private var sort = "newest"
    @State private var contentSection = "all"
    @State private var layout = Layout.grid
    @State private var usesDateFilter = false
    @State private var fromDate = Calendar.current.date(byAdding: .year, value: -1, to: Date()) ?? Date()
    @State private var toDate = Date()
    @State private var lockedPost: PostSummary?
    @State private var answer = ""
    @State private var notice: String?
    @State private var showsNotice = false
    @State private var commentsPost: PostSummary?
    @State private var profileUser: PostUser?
    @State private var sharePost: PostSummary?
    @State private var timeline: PlaceTimeline?
    @State private var timelineRange = "all"
    @State private var selectedYear: Int?

    init(location: LocationSelection) {
        self.location = location
        _posts = State(initialValue: location.posts)
        _position = State(initialValue: .region(.init(center: location.coordinate, span: .init(latitudeDelta: 0.08, longitudeDelta: 0.08))))
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Map(position: $position) { Marker(location.name, coordinate: location.coordinate).tint(.teal) }
                    .mapStyle(.standard(elevation: .realistic)).frame(height: 210)

                detailControls
                .padding(14).background(.bar)

                postContent
            }
            .navigationTitle("地点内容")
            .navigationBarTitleDisplayMode(.inline)
            .task(id: query + sort + String(usesDateFilter) + fromDate.description + toDate.description) { await load() }
            .task(id: timelineRange + String(selectedYear ?? 0)) { await loadTimeline() }
            .onChange(of: events.contentRevision) { _, _ in Task { await load(); await loadTimeline() } }
            .fullScreenCover(item: $selectedPost) { PostDetailView(post: $0).environmentObject(session) }
            .sheet(item: $lockedPost) { post in unlockSheet(post) }
            .sheet(item: $commentsPost) { CommentsSheet(post: $0).environmentObject(session) }
            .sheet(item: $profileUser) { PublicProfileSheet(userId: $0.id).environmentObject(session) }
            .sheet(item: $sharePost) { ShareToChatSheet(post: $0).environmentObject(session) }
            .alert("提示", isPresented: noticeBinding) {
                Button("知道了") {}
            } message: {
                Text(notice ?? "")
            }
        }
    }

    private var noticeBinding: Binding<Bool> {
        Binding(
            get: { showsNotice },
            set: { value in
                showsNotice = value
                if !value { notice = nil }
            }
        )
    }

    @ViewBuilder
    private var postContent: some View {
        if displayedPosts.isEmpty {
            locationEmptyState
        } else if layout == .grid {
            gridContent
        } else {
            feedContent
        }
    }

    private var locationEmptyState: some View {
        ContentUnavailableView {
            Label(emptyTitle, systemImage: emptyIcon)
        } description: {
            Text(emptyDescription)
        } actions: {
            if contentSection != "all" || !query.isEmpty || usesDateFilter {
                Button("查看全部内容") {
                    contentSection = "all"
                    query = ""
                    usesDateFilter = false
                    sort = "newest"
                }
            }
        }
    }

    private var emptyTitle: String {
        if contentSection == "mine" { return "当前地点还没有我的记忆" }
        if !query.isEmpty || usesDateFilter { return "当前筛选条件暂无内容" }
        return "当前地点暂无公开内容"
    }

    private var emptyDescription: String {
        if contentSection == "mine" { return "你可以发布第一条照片、视频或文字故事，把此刻留在这里。" }
        if !query.isEmpty || usesDateFilter { return "换个关键词、时间范围或内容分区再试试。" }
        return "成为第一个把这段地点记忆留在 Here 的人。"
    }

    private var emptyIcon: String {
        contentSection == "mine" ? "person.crop.circle.badge.plus" : "photo.badge.plus"
    }

    private var detailControls: some View {
        VStack(spacing: 10) {
            detailHeader
            if timeline != nil { placeActions }
            if let timeline { timelineSummary(timeline) }
            contentSectionBar
            searchBar
            sortBar
            timelineFilters
            if usesDateFilter { dateFilterBar }
        }
    }

    private var searchBar: some View {
        HStack {
            Image(systemName: "magnifyingglass")
            TextField("搜索班级、届别、活动或人物", text: $query)
            if !query.isEmpty {
                Button { query = "" } label: { Image(systemName: "xmark.circle.fill") }
            }
        }
        .padding(.horizontal, 12)
        .frame(height: 42)
        .background(Color(.secondarySystemBackground), in: Capsule())
    }

    private var sortBar: some View {
        HStack {
            Picker("排序", selection: $sort) {
                Text("最新").tag("newest")
                Text("热榜").tag("hot")
                Text("历史").tag("history")
                Text("我的").tag("mine")
            }
            .pickerStyle(.segmented)
            Toggle("日期", isOn: $usesDateFilter).labelsHidden()
            Image(systemName: "calendar").foregroundStyle(.secondary)
        }
    }

    private var contentSectionBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                contentChip("全部", value: "all", icon: "square.grid.2x2")
                contentChip("照片", value: "photo", icon: "photo")
                contentChip("视频", value: "video", icon: "play.rectangle")
                contentChip("故事", value: "story", icon: "text.bubble")
                contentChip("我的记忆", value: "mine", icon: "person.crop.circle")
                contentChip("热门", value: "hot", icon: "flame.fill")
                contentChip("最新", value: "latest", icon: "sparkles")
                contentChip("历史", value: "history", icon: "clock.arrow.circlepath")
            }
            .font(.caption.bold())
        }
        .accessibilityIdentifier("location.content.sections")
    }

    private func contentChip(_ title: String, value: String, icon: String) -> some View {
        Button {
            contentSection = value
            if value == "hot" { sort = "hot" }
            if value == "latest" { sort = "newest" }
            if value == "history" { sort = "history" }
            if value == "mine" { sort = "mine" }
        } label: {
            Label(title, systemImage: icon)
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(contentSection == value ? Color.teal.opacity(0.26) : Color(.secondarySystemBackground), in: Capsule())
        }
        .buttonStyle(.plain)
    }

    private var dateFilterBar: some View {
        HStack {
            DatePicker("从", selection: $fromDate, displayedComponents: .date)
            DatePicker("到", selection: $toDate, displayedComponents: .date)
        }
        .font(.caption)
    }

    private var detailHeader: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(location.name).font(.headline)
                Text(location.subtitle).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer()
            headerActions
            Button("完成") { dismiss() }
                .font(.caption.bold())
        }
    }

    private var headerActions: some View {
        HStack(spacing: 8) {
            Button { layout = layout == .grid ? .feed : .grid } label: {
                Image(systemName: layout == .grid ? "rectangle.portrait.on.rectangle.portrait" : "square.grid.2x2")
            }
        }
    }

    private var shareText: String { "\(location.name) · Here 此地" }

    private var placeActions: some View {
        HStack(spacing: 4) {
            relationshipButton("收藏", icon: "star", selectedIcon: "star.fill", type: "favorite")
            relationshipButton("想去", icon: "bookmark", selectedIcon: "bookmark.fill", type: "want_to_go")
            relationshipButton("去过", icon: "checkmark.circle", selectedIcon: "checkmark.circle.fill", type: "visited")
            Button(action: openDirections) {
                actionLabel("导航", icon: "arrow.triangle.turn.up.right.diamond")
            }
            .buttonStyle(.plain)
            ShareLink(item: shareText) {
                actionLabel("分享", icon: "square.and.arrow.up")
            }
            .buttonStyle(.plain)
        }
        .accessibilityIdentifier("location.relationship.actions")
    }

    private func relationshipButton(_ title: String, icon: String, selectedIcon: String, type: String) -> some View {
        let selected = relationshipIsActive(type)
        let inferredVisit = type == "visited" && selected && timeline?.relationships.visitedManually != true
        return Button {
            Task { await toggleRelationship(type) }
        } label: {
            actionLabel(inferredVisit ? "已去过" : title, icon: selected ? selectedIcon : icon)
                .foregroundStyle(selected ? Color.teal : Color.primary)
        }
        .buttonStyle(.plain)
        .disabled(inferredVisit)
    }

    private func actionLabel(_ title: String, icon: String) -> some View {
        VStack(spacing: 4) {
            Image(systemName: icon).font(.body.weight(.semibold))
            Text(title).font(.caption2.bold()).lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 46)
        .contentShape(Rectangle())
    }

    private func relationshipIsActive(_ type: String) -> Bool {
        guard let relationships = timeline?.relationships else { return false }
        switch type {
        case "want_to_go": return relationships.wantToGo
        case "visited": return relationships.visited
        default: return relationships.favorite
        }
    }

    private func openDirections() {
        let placemark = MKPlacemark(coordinate: location.coordinate)
        let item = MKMapItem(placemark: placemark)
        item.name = location.name
        item.openInMaps(launchOptions: [MKLaunchOptionsDirectionsModeKey: MKLaunchOptionsDirectionsModeDriving])
    }

    private var gridContent: some View {
        ScrollView {
            LazyVGrid(columns: [.init(.flexible(), spacing: 3), .init(.flexible())], spacing: 3) {
                ForEach(displayedPosts) { post in
                    Button { open(post) } label: {
                        ZStack(alignment: .bottomLeading) {
                            AsyncImage(url: post.mediaAssets.first?.displayURL) { phase in
                                if let image = phase.image { image.resizable().scaledToFill() }
                                else { Color.gray.opacity(0.18) }
                            }
                            .frame(height: 255).clipped()
                            LinearGradient(colors: [.clear, .black.opacity(0.72)], startPoint: .center, endPoint: .bottom)
                            VStack(alignment: .leading, spacing: 4) {
                                if post.locked == true { Label("回答问题查看", systemImage: "lock.fill") }
                                Text(post.title ?? post.description ?? "留在这里的回忆").lineLimit(2)
                                HStack { Text(post.user.nickname); Spacer(); Label(String(post.likeCount), systemImage: "heart") }
                                    .font(.caption2)
                            }.font(.caption.bold()).foregroundStyle(.white).padding(9)
                        }
                    }.buttonStyle(.plain)
                }
            }
        }
    }

    private var feedContent: some View {
        ScrollView(.vertical) {
            LazyVStack(spacing: 0) {
                ForEach(Array(displayedPosts.enumerated()), id: \.element.id) { index, post in
                    if post.locked == true {
                        Button { lockedPost = post } label: {
                            VStack(spacing: 14) { Image(systemName: "lock.fill").font(.largeTitle); Text(post.title ?? "受保护的回忆"); Text("回答发布者的问题后查看").font(.caption) }
                                .frame(maxWidth: .infinity).containerRelativeFrame(.vertical).background(.black).foregroundStyle(.white)
                        }
                    } else {
                        ImmersivePostView(
                            post: post,
                            feedPosition: post.recommendation?.position ?? index,
                            onAvatar: { profileUser = post.user },
                            onComments: { commentsPost = post },
                            onShare: { sharePost = post },
                            onLocation: {},
                            onNotInterested: { posts.removeAll { $0.id == post.id } }
                        )
                            .environmentObject(session).containerRelativeFrame(.vertical)
                    }
                }
            }.scrollTargetLayout()
        }.scrollTargetBehavior(.paging).background(.black)
    }

    private func open(_ post: PostSummary) { post.locked == true ? (lockedPost = post) : (selectedPost = post) }

    private func timelineSummary(_ timeline: PlaceTimeline) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label("\(timeline.stats.postCount) 段地点记忆", systemImage: "clock.arrow.circlepath")
                Spacer()
                Label("\(timeline.stats.collectionCount)", systemImage: "star.fill")
            }
            .font(.caption.bold())
            HStack(spacing: 8) {
                timelineMetric("今天", timeline.buckets.today)
                timelineMetric("本周", timeline.buckets.week)
                timelineMetric("本月", timeline.buckets.month)
                timelineMetric("今年", timeline.buckets.year)
                timelineMetric("全部", timeline.buckets.all)
            }
        }
        .padding(11)
        .background(Color.teal.opacity(0.1), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .accessibilityIdentifier("location.timeline.summary")
        .overlay(alignment: .bottomLeading) {
            if let hiddenCount = timeline.stats.hiddenCount, hiddenCount > 0 {
                Label("有 \(hiddenCount) 段记忆因隐私设置未展示", systemImage: "lock.fill")
                    .font(.caption2.bold())
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 12)
                    .padding(.bottom, 6)
            }
        }
    }

    private func timelineMetric(_ label: String, _ value: Int) -> some View {
        VStack(spacing: 2) {
            Text("\(value)").font(.caption.bold())
            Text(label).font(.caption2).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }

    private var timelineFilters: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                timelineFilter("今天", value: "today")
                timelineFilter("本周", value: "week")
                timelineFilter("本月", value: "month")
                timelineFilter("今年", value: "year")
                timelineFilter("全部历史", value: "all")
                ForEach(timeline?.buckets.years.prefix(6) ?? []) { bucket in
                    Button("\(bucket.year)年 \(bucket.count)") {
                        selectedYear = bucket.year
                        timelineRange = "all"
                        Task { await loadTimeline() }
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(selectedYear == bucket.year ? Color.teal.opacity(0.26) : Color(.secondarySystemBackground), in: Capsule())
                }
            }
            .font(.caption.bold())
        }
    }

    private func timelineFilter(_ title: String, value: String) -> some View {
        Button(title) {
            selectedYear = nil
            timelineRange = value
            Task { await loadTimeline() }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(timelineRange == value && selectedYear == nil ? Color.teal.opacity(0.26) : Color(.secondarySystemBackground), in: Capsule())
    }

    private func unlockSheet(_ post: PostSummary) -> some View {
        NavigationStack {
            Form { Section("发布者的问题") { Text(post.accessQuestion ?? "请回答问题"); TextField("输入答案", text: $answer) } }
                .navigationTitle("解锁回忆")
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("验证") { Task { await unlock(post) } } } }
        }.presentationDetents([.medium])
    }

    @MainActor private func load() async {
        guard let id = UUID(uuidString: location.id) else { return }
        posts = (try? await APIClient.shared.placePosts(token: session.accessToken, placeId: id, query: query, sort: sort, from: usesDateFilter ? fromDate : nil, to: usesDateFilter ? toDate : nil)) ?? []
    }

    @MainActor private func loadTimeline() async {
        guard let id = UUID(uuidString: location.id) else { return }
        timeline = try? await APIClient.shared.placeTimeline(token: session.accessToken, placeId: id, range: timelineRange, year: selectedYear)
    }

    @MainActor private func toggleRelationship(_ type: String) async {
        guard let token = session.accessToken, let id = UUID(uuidString: location.id) else { return }
        do {
            let active = try await APIClient.shared.togglePlaceCollection(token: token, placeId: id, type: type)
            if let old = timeline {
                let previous = old.relationships
                let next = PlaceRelationships(
                    favorite: type == "favorite" ? active : previous.favorite,
                    wantToGo: type == "want_to_go" ? active : previous.wantToGo,
                    visited: type == "visited" ? (active || !old.mine.isEmpty) : previous.visited,
                    visitedManually: type == "visited" ? active : previous.visitedManually
                )
                let favoriteDelta = type == "favorite" && previous.favorite != active ? (active ? 1 : -1) : 0
                timeline = PlaceTimeline(
                    place: old.place,
                    stats: PlaceTimelineStats(
                        postCount: old.stats.postCount,
                        collectionCount: max(0, old.stats.collectionCount + favoriteDelta),
                        hiddenCount: old.stats.hiddenCount
                    ),
                    collected: next.favorite,
                    relationships: next,
                    buckets: old.buckets,
                    latest: old.latest,
                    hot: old.hot,
                    mine: old.mine,
                    publicHistory: old.publicHistory
                )
                events.notifyContentChanged()
            } else {
                await loadTimeline()
            }
        } catch {
            notice = error.localizedDescription
            showsNotice = true
        }
    }

    @MainActor private func unlock(_ post: PostSummary) async {
        guard let token = session.accessToken else { return }
        do { try await APIClient.shared.unlockPost(token: token, postId: post.id, answer: answer); lockedPost = nil; answer = ""; await load() }
        catch {
            notice = error.localizedDescription
            showsNotice = true
        }
    }

    private enum Layout { case grid, feed }

    private var displayedPosts: [PostSummary] {
        let filtered = posts.filter { post in
            switch contentSection {
            case "photo":
                return post.mediaAssets.contains { $0.mediaType == "image" }
            case "video":
                return post.mediaAssets.contains { $0.mediaType == "video" }
            case "story":
                return !(post.description ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            case "mine":
                return post.user.id == session.user?.id
            default:
                return true
            }
        }
        if contentSection == "hot" {
            return filtered.sorted { ($0.likeCount + $0.commentCount * 2 + $0.shareCount * 3) > ($1.likeCount + $1.commentCount * 2 + $1.shareCount * 3) }
        }
        if contentSection == "latest" {
            return filtered.sorted { ($0.shotAt ?? $0.publishedAt ?? $0.createdAt) > ($1.shotAt ?? $1.publishedAt ?? $1.createdAt) }
        }
        if contentSection == "history" {
            return filtered.sorted { ($0.shotAt ?? $0.publishedAt ?? $0.createdAt) < ($1.shotAt ?? $1.publishedAt ?? $1.createdAt) }
        }
        return filtered
    }
}
