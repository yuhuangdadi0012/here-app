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
    let location: LocationSelection
    @State private var posts: [PostSummary]
    @State private var selectedPost: PostSummary?
    @State private var position: MapCameraPosition
    @State private var query = ""
    @State private var sort = "newest"
    @State private var layout = Layout.grid
    @State private var usesDateFilter = false
    @State private var fromDate = Calendar.current.date(byAdding: .year, value: -1, to: Date()) ?? Date()
    @State private var toDate = Date()
    @State private var lockedPost: PostSummary?
    @State private var answer = ""
    @State private var notice: String?
    @State private var commentsPost: PostSummary?
    @State private var profileUser: PostUser?
    @State private var sharePost: PostSummary?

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

                VStack(spacing: 10) {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(location.name).font(.headline)
                            Text(location.subtitle).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                        }
                        Spacer()
                        Button { layout = layout == .grid ? .feed : .grid } label: {
                            Image(systemName: layout == .grid ? "rectangle.portrait.on.rectangle.portrait" : "square.grid.2x2")
                        }
                    }
                    HStack {
                        Image(systemName: "magnifyingglass")
                        TextField("搜索班级、届别、活动或人物", text: $query)
                        if !query.isEmpty { Button { query = "" } label: { Image(systemName: "xmark.circle.fill") } }
                    }
                    .padding(.horizontal, 12).frame(height: 42).background(Color(.secondarySystemBackground), in: Capsule())
                    HStack {
                        Picker("排序", selection: $sort) { Text("最新").tag("newest"); Text("热榜").tag("hot") }.pickerStyle(.segmented)
                        Toggle("日期", isOn: $usesDateFilter).labelsHidden()
                        Image(systemName: "calendar").foregroundStyle(.secondary)
                    }
                    if usesDateFilter {
                        HStack { DatePicker("从", selection: $fromDate, displayedComponents: .date); DatePicker("到", selection: $toDate, displayedComponents: .date) }.font(.caption)
                    }
                }
                .padding(14).background(.bar)

                Group {
                    if posts.isEmpty { ContentUnavailableView("没有符合条件的回忆", systemImage: "photo.on.rectangle.angled") }
                    else if layout == .grid { gridContent }
                    else { feedContent }
                }
            }
            .navigationTitle("地点内容")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("完成") { dismiss() } } }
            .task(id: query + sort + String(usesDateFilter) + fromDate.description + toDate.description) { await load() }
            .fullScreenCover(item: $selectedPost) { PostDetailView(post: $0).environmentObject(session) }
            .sheet(item: $lockedPost) { post in unlockSheet(post) }
            .sheet(item: $commentsPost) { CommentsSheet(post: $0).environmentObject(session) }
            .sheet(item: $profileUser) { PublicProfileSheet(userId: $0.id).environmentObject(session) }
            .sheet(item: $sharePost) { ShareToChatSheet(post: $0).environmentObject(session) }
            .alert("提示", isPresented: Binding(get: { notice != nil }, set: { if !$0 { notice = nil } })) { Button("知道了") {} } message: { Text(notice ?? "") }
        }
    }

    private var gridContent: some View {
        ScrollView {
            LazyVGrid(columns: [.init(.flexible(), spacing: 3), .init(.flexible())], spacing: 3) {
                ForEach(posts) { post in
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
                ForEach(posts) { post in
                    if post.locked == true {
                        Button { lockedPost = post } label: {
                            VStack(spacing: 14) { Image(systemName: "lock.fill").font(.largeTitle); Text(post.title ?? "受保护的回忆"); Text("回答发布者的问题后查看").font(.caption) }
                                .frame(maxWidth: .infinity).containerRelativeFrame(.vertical).background(.black).foregroundStyle(.white)
                        }
                    } else {
                        ImmersivePostView(
                            post: post,
                            onAvatar: { profileUser = post.user },
                            onComments: { commentsPost = post },
                            onShare: { sharePost = post },
                            onLocation: {}
                        )
                            .environmentObject(session).containerRelativeFrame(.vertical)
                    }
                }
            }.scrollTargetLayout()
        }.scrollTargetBehavior(.paging).background(.black)
    }

    private func open(_ post: PostSummary) { post.locked == true ? (lockedPost = post) : (selectedPost = post) }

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

    @MainActor private func unlock(_ post: PostSummary) async {
        guard let token = session.accessToken else { return }
        do { try await APIClient.shared.unlockPost(token: token, postId: post.id, answer: answer); lockedPost = nil; answer = ""; await load() }
        catch { notice = error.localizedDescription }
    }

    private enum Layout { case grid, feed }
}
