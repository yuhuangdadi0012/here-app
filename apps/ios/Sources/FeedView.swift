import SwiftUI

struct FeedView: View {
    @State private var posts: [PostSummary] = []
    @State private var selectedChannel = FeedChannel.recommended
    @State private var isLoading = false
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            ZStack {
                Color(red: 0.95, green: 0.94, blue: 0.89)
                    .ignoresSafeArea()

                Circle()
                    .fill(Color.teal.opacity(0.14))
                    .frame(width: 330, height: 330)
                    .blur(radius: 4)
                    .offset(x: -160, y: -330)

                content
            }
            .safeAreaInset(edge: .top, spacing: 0) {
                FeedChannelHeader(selection: $selectedChannel, isLoading: isLoading)
            }
            .toolbar(.hidden, for: .navigationBar)
            .task { await loadFeed() }
        }
    }

    @ViewBuilder
    private var content: some View {
        if isLoading && posts.isEmpty {
            VStack(spacing: 16) {
                ProgressView()
                    .controlSize(.large)
                Text("正在寻找留在地图上的回忆…")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        } else if let errorMessage, posts.isEmpty {
            ContentUnavailableView {
                Label("暂时连不上 Here", systemImage: "wifi.exclamationmark")
            } description: {
                Text(errorMessage)
            } actions: {
                Button("重新加载") { Task { await loadFeed() } }
                    .buttonStyle(.borderedProminent)
                    .tint(.teal)
            }
        } else {
            ScrollView {
                LazyVStack(spacing: 22) {
                    switch selectedChannel {
                    case .recommended:
                        if posts.isEmpty {
                            feedEmptyState
                        } else {
                            ForEach(posts) { post in
                                MemoryCard(post: post)
                            }
                        }
                    case .nearby:
                        channelPlaceholder(
                            title: "附近的回忆即将抵达",
                            message: "下一阶段会按当前位置与时间范围筛选公开内容。现在可以先到地图页发现地点。",
                            icon: "location.circle"
                        )
                    case .following:
                        channelPlaceholder(
                            title: "从人生地图开始关注",
                            message: "关注关系与授权内容将在社交阶段接入，这里不会用虚构数据填满页面。",
                            icon: "person.2.circle"
                        )
                    }
                }
                .scrollTargetLayout()
                .padding(.horizontal, 18)
                .padding(.top, 14)
                .padding(.bottom, 28)
                .id(selectedChannel)
                .transition(.opacity.combined(with: .move(edge: .trailing)))
            }
            .scrollIndicators(.hidden)
            .scrollTargetBehavior(.viewAligned)
            .refreshable { await loadFeed() }
            .animation(.snappy(duration: 0.28), value: selectedChannel)
        }
    }

    private var feedEmptyState: some View {
        ContentUnavailableView(
            "第一段公开回忆还在路上",
            systemImage: "photo.on.rectangle.angled",
            description: Text("发布一张绑定地点的照片并通过审核后，它会出现在这里。")
        )
        .frame(minHeight: 420)
    }

    private func channelPlaceholder(title: String, message: String, icon: String) -> some View {
        ContentUnavailableView(
            title,
            systemImage: icon,
            description: Text(message)
        )
        .frame(minHeight: 420)
    }

    @MainActor
    private func loadFeed() async {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        do {
            posts = try await APIClient.shared.publicFeed()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

private enum FeedChannel: String, CaseIterable, Identifiable {
    case recommended
    case nearby
    case following

    var id: Self { self }
    var title: String {
        switch self {
        case .recommended: "推荐"
        case .nearby: "附近"
        case .following: "关注"
        }
    }
}

private struct FeedChannelHeader: View {
    @Binding var selection: FeedChannel
    let isLoading: Bool
    @Namespace private var selectionIndicator

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                HStack {
                    Text("HERE")
                        .font(.caption.bold())
                        .tracking(3.5)
                        .foregroundStyle(.teal)
                    Spacer()
                    Image(systemName: "globe.asia.australia.fill")
                        .font(.title3)
                        .foregroundStyle(.teal)
                        .accessibilityHidden(true)
                }

                HStack(spacing: 24) {
                    ForEach(FeedChannel.allCases) { channel in
                        Button {
                            withAnimation(.snappy(duration: 0.26)) {
                                selection = channel
                            }
                        } label: {
                            VStack(spacing: 6) {
                                Text(channel.title)
                                    .font(.subheadline.weight(selection == channel ? .bold : .medium))
                                    .foregroundStyle(selection == channel ? .primary : .secondary)

                                ZStack {
                                    Capsule()
                                        .fill(.clear)
                                    if selection == channel {
                                        Capsule()
                                            .fill(Color.teal)
                                            .matchedGeometryEffect(id: "channel-indicator", in: selectionIndicator)
                                    }
                                }
                                .frame(width: 22, height: 3)
                            }
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(selection == channel ? .isSelected : [])
                    }
                }
            }
            .frame(height: 50)
            .padding(.horizontal, 18)

            ZStack(alignment: .leading) {
                Rectangle()
                    .fill(Color.primary.opacity(0.06))
                    .frame(height: 0.5)
                if isLoading {
                    Capsule()
                        .fill(Color.teal)
                        .frame(width: 92, height: 2)
                        .transition(.opacity)
                }
            }
        }
        .background(.ultraThinMaterial)
        .animation(.easeInOut(duration: 0.2), value: isLoading)
    }
}

private struct MemoryCard: View {
    let post: PostSummary

    var body: some View {
        ZStack(alignment: .bottom) {
            AsyncImage(url: APIClient.mediaURL(for: post.mediaAssets.first?.originalUrl)) { phase in
                switch phase {
                case .empty:
                    ZStack {
                        Color.teal.opacity(0.12)
                        ProgressView()
                    }
                case .success(let image):
                    image
                        .resizable()
                        .scaledToFill()
                case .failure:
                    ZStack {
                        LinearGradient(colors: [.teal.opacity(0.7), .orange.opacity(0.65)], startPoint: .top, endPoint: .bottom)
                        Image(systemName: "photo.badge.exclamationmark")
                            .font(.largeTitle)
                            .foregroundStyle(.white)
                    }
                @unknown default:
                    Color.gray.opacity(0.2)
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: 510)
            .clipped()

            LinearGradient(
                colors: [.clear, .black.opacity(0.08), .black.opacity(0.86)],
                startPoint: .top,
                endPoint: .bottom
            )

            VStack(alignment: .leading, spacing: 12) {
                Spacer()

                if let place = post.place {
                    Label(place.name, systemImage: "mappin.and.ellipse")
                        .font(.subheadline.bold())
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(.ultraThinMaterial, in: Capsule())
                }

                Text(post.description ?? post.title ?? "一段留在这里的回忆")
                    .font(.title2.bold())
                    .lineLimit(3)

                HStack(spacing: 10) {
                    Circle()
                        .fill(.white.opacity(0.2))
                        .frame(width: 34, height: 34)
                        .overlay {
                            Text(String(post.user.nickname.prefix(1)))
                                .font(.subheadline.bold())
                        }

                    VStack(alignment: .leading, spacing: 1) {
                        Text(post.user.nickname)
                            .font(.subheadline.bold())
                        Text(post.relativeTime)
                            .font(.caption)
                            .foregroundStyle(.white.opacity(0.72))
                    }

                    Spacer()

                    Label("\(post.likeCount)", systemImage: "heart")
                    Label("\(post.commentCount)", systemImage: "bubble")
                    ShareLink(item: post.shareText) {
                        Image(systemName: "square.and.arrow.up")
                    }
                    .accessibilityLabel("分享这段回忆")
                }
                .font(.subheadline)
            }
            .foregroundStyle(.white)
            .padding(20)
        }
        .frame(height: 510)
        .clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
        .shadow(color: .black.opacity(0.14), radius: 24, y: 14)
        .accessibilityElement(children: .contain)
    }
}

private extension PostSummary {
    var shareText: String {
        let placeName = place?.name ?? "这里"
        return "\(description ?? title ?? "一段回忆") · \(placeName) · Here"
    }

    var relativeTime: String {
        let value = publishedAt ?? createdAt
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        guard let date = formatter.date(from: value) else { return "刚刚" }
        let relativeFormatter = RelativeDateTimeFormatter()
        relativeFormatter.locale = Locale(identifier: "zh_Hans_CN")
        return relativeFormatter.localizedString(for: date, relativeTo: Date())
    }
}
