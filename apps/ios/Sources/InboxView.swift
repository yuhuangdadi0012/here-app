import SwiftUI

struct InboxView: View {
    @EnvironmentObject private var session: AppSession
    @StateObject private var realtime = RealtimeMessagesClient()
    @State private var conversations: [ConversationSummary] = []
    @State private var notifications: [NotificationItem] = []
    @State private var isLoading = false
    @State private var errorMessage: String?
    @State private var selectedShortcut: NotificationCategory?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    interactionShortcuts
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                }

                Section("私信") {
                    if isLoading && conversations.isEmpty {
                        HStack { Spacer(); ProgressView(); Spacer() }
                    } else if let errorMessage, conversations.isEmpty {
                        Text(errorMessage).foregroundStyle(.red)
                    } else if conversations.isEmpty {
                        ContentUnavailableView("还没有消息", systemImage: "message", description: Text("从内容页分享给朋友，就会开启会话。"))
                    } else {
                        ForEach(conversations) { conversation in
                            NavigationLink {
                                ChatView(conversation: conversation)
                            } label: {
                                ConversationRow(conversation: conversation)
                            }
                        }
                    }
                }
            }
            .listStyle(.plain)
            .navigationTitle("消息")
            .refreshable { await load() }
            .task {
                await load()
                if let token = session.accessToken { realtime.start(token: token) }
            }
            .onReceive(NotificationCenter.default.publisher(for: .hereRealtimeMessage)) { _ in
                Task { await load() }
            }
        }
    }

    private var interactionShortcuts: some View {
        HStack(spacing: 0) {
            MessageShortcut(icon: "heart.fill", color: .red, title: "赞和收藏") { selectedShortcut = .likes }
            MessageShortcut(icon: "bubble.left.and.bubble.right.fill", color: .orange, title: "评论") { selectedShortcut = .comments }
            MessageShortcut(icon: "person.badge.plus", color: .teal, title: "新粉丝") { selectedShortcut = .followers }
            MessageShortcut(icon: "bell.fill", color: .blue, title: "系统通知") { selectedShortcut = .system }
        }
        .padding(.vertical, 14)
        .sheet(item: $selectedShortcut) { category in
            NotificationList(
                category: category,
                notifications: notifications.filter { category.matches($0.type) }
            )
            .environmentObject(session)
        }
    }

    @MainActor
    private func load() async {
        guard let token = session.accessToken else { return }
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            async let loadedConversations = APIClient.shared.conversations(token: token)
            async let loadedNotifications = APIClient.shared.notifications(token: token)
            let loaded = try await (loadedConversations, loadedNotifications)
            conversations = loaded.0
            notifications = loaded.1.items
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

private struct MessageShortcut: View {
    let icon: String
    let color: Color
    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 7) {
                Circle().fill(color.gradient).frame(width: 48, height: 48)
                    .overlay { Image(systemName: icon).foregroundStyle(.white) }
                Text(title).font(.caption2).foregroundStyle(.primary).lineLimit(1)
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.plain)
    }
}

private enum NotificationCategory: String, Identifiable {
    case likes, comments, followers, system
    var id: Self { self }
    var title: String {
        switch self {
        case .likes: "赞和收藏"
        case .comments: "评论"
        case .followers: "新粉丝"
        case .system: "系统通知"
        }
    }
    func matches(_ type: String) -> Bool {
        switch self {
        case .likes: type == "like"
        case .comments: type == "comment"
        case .followers: type == "follow"
        case .system: ["message", "moderation", "system", "place_update"].contains(type)
        }
    }
}

private struct NotificationList: View {
    @EnvironmentObject private var session: AppSession
    @Environment(\.dismiss) private var dismiss
    let category: NotificationCategory
    let notifications: [NotificationItem]

    var body: some View {
        NavigationStack {
            List(notifications) { notification in
                HStack(spacing: 12) {
                    Circle().fill(notification.isRead ? Color.gray.opacity(0.12) : Color.teal.opacity(0.18)).frame(width: 42, height: 42)
                        .overlay { Text(String(notification.actor?.nickname.prefix(1) ?? "H")).foregroundStyle(.teal) }
                    VStack(alignment: .leading, spacing: 3) {
                        Text(notification.title).font(.subheadline.bold())
                        Text(notification.body).font(.caption).foregroundStyle(.secondary)
                        Text(notification.createdAt.notificationTime).font(.caption2).foregroundStyle(.tertiary)
                    }
                }
            }
            .overlay {
                if notifications.isEmpty {
                    ContentUnavailableView("暂无\(category.title)", systemImage: "bell.slash")
                }
            }
            .navigationTitle(category.title)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("完成") { dismiss() } } }
            .task {
                guard let token = session.accessToken else { return }
                try? await APIClient.shared.markNotificationsRead(token: token)
            }
        }
    }
}

private extension String {
    var notificationTime: String {
        let parser = ISO8601DateFormatter()
        parser.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        guard let date = parser.date(from: self) else { return "刚刚" }
        return date.formatted(.relative(presentation: .named))
    }
}

private struct ConversationRow: View {
    let conversation: ConversationSummary

    private var person: SocialUser? { conversation.participants.first }

    var body: some View {
        HStack(spacing: 12) {
            Circle().fill(.teal.gradient).frame(width: 54, height: 54)
                .overlay { Text(String(person?.nickname.prefix(1) ?? "H")).font(.headline).foregroundStyle(.white) }
                .overlay(alignment: .topTrailing) {
                    if conversation.unreadCount > 0 {
                        Text("\(conversation.unreadCount)").font(.caption2.bold()).foregroundStyle(.white)
                            .padding(5).background(.red, in: Circle()).offset(x: 4, y: -4)
                    }
                }
            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Text(person?.nickname ?? "Here 好友").font(.headline)
                    Spacer()
                    Text(conversation.updatedAt.shortMessageTime).font(.caption2).foregroundStyle(.secondary)
                }
                Text(lastMessagePreview)
                    .font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
            }
        }
        .padding(.vertical, 5)
    }

    private var lastMessagePreview: String {
        guard let message = conversation.lastMessage else { return "开始聊天" }
        if message.post != nil { return "[地点内容] \(message.text ?? "分享了一段回忆")" }
        return message.text ?? "新消息"
    }
}

private struct ChatView: View {
    @EnvironmentObject private var session: AppSession
    @StateObject private var realtime = RealtimeMessagesClient()
    let conversation: ConversationSummary
    @State private var messages: [MessageItem] = []
    @State private var text = ""
    @State private var selectedPost: PostSummary?

    private var person: SocialUser? { conversation.participants.first }

    var body: some View {
        VStack(spacing: 0) {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 12) {
                        ForEach(messages) { message in
                            MessageBubble(message: message, isMine: message.sender.id == session.user?.id) {
                                selectedPost = message.post
                            }
                            .id(message.id)
                        }
                    }
                    .padding()
                }
                .background(Color(red: 0.95, green: 0.94, blue: 0.91))
                .onChange(of: messages.count) { _, _ in
                    if let last = messages.last { withAnimation { proxy.scrollTo(last.id, anchor: .bottom) } }
                }
            }

            HStack(spacing: 10) {
                TextField("发消息…", text: $text, axis: .vertical)
                    .textFieldStyle(.roundedBorder)
                    .lineLimit(1...4)
                Button { Task { await send() } } label: {
                    Image(systemName: "paperplane.fill")
                        .frame(width: 42, height: 42).background(.teal, in: Circle()).foregroundStyle(.white)
                }
                .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            .padding()
            .background(.ultraThinMaterial)
        }
        .navigationTitle(person?.nickname ?? "聊天")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            await load()
            if let token = session.accessToken { realtime.start(token: token) }
        }
        .onReceive(NotificationCenter.default.publisher(for: .hereRealtimeMessage)) { notification in
            guard let rawId = notification.userInfo?["conversationId"] as? String,
                  rawId == conversation.id.uuidString else { return }
            Task { await load() }
        }
        .fullScreenCover(item: $selectedPost) { post in PostDetailView(post: post) }
    }

    @MainActor private func load() async {
        guard let token = session.accessToken else { return }
        messages = (try? await APIClient.shared.messages(token: token, conversationId: conversation.id)) ?? []
    }

    @MainActor private func send() async {
        guard let token = session.accessToken else { return }
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { return }
        if let message = try? await APIClient.shared.sendMessage(token: token, conversationId: conversation.id, text: value) {
            messages.append(message)
            text = ""
        }
    }
}

private struct MessageBubble: View {
    let message: MessageItem
    let isMine: Bool
    let onPost: () -> Void

    var body: some View {
        HStack(alignment: .bottom) {
            if isMine { Spacer(minLength: 50) }
            VStack(alignment: isMine ? .trailing : .leading, spacing: 6) {
                if let post = message.post {
                    Button(action: onPost) {
                        HStack(spacing: 8) {
                            AsyncImage(url: post.mediaAssets.first?.displayURL) { phase in
                                if let image = phase.image { image.resizable().scaledToFill() } else { Color.gray.opacity(0.2) }
                            }
                            .frame(width: 64, height: 78).clipShape(RoundedRectangle(cornerRadius: 10))
                            VStack(alignment: .leading, spacing: 4) {
                                Text(post.place?.name ?? "地点回忆").font(.subheadline.bold())
                                Text(post.description ?? "分享了一段内容").font(.caption).lineLimit(2)
                                Text(post.memoryTimeText).font(.caption2).foregroundStyle(.secondary)
                            }
                        }
                        .padding(9)
                        .background(Color.white, in: RoundedRectangle(cornerRadius: 14))
                    }
                    .buttonStyle(.plain)
                }
                if let text = message.text {
                    Text(text)
                        .padding(.horizontal, 13).padding(.vertical, 9)
                        .background(isMine ? Color.teal : Color.white, in: RoundedRectangle(cornerRadius: 16))
                        .foregroundStyle(isMine ? .white : .primary)
                }
                Text(message.createdAt.shortMessageTime).font(.caption2).foregroundStyle(.secondary)
            }
            if !isMine { Spacer(minLength: 50) }
        }
    }
}

private extension String {
    var shortMessageTime: String {
        let parser = ISO8601DateFormatter()
        parser.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        guard let date = parser.date(from: self) else { return "" }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_Hans_CN")
        formatter.dateFormat = Calendar.current.isDateInToday(date) ? "HH:mm" : "M月d日"
        return formatter.string(from: date)
    }
}
