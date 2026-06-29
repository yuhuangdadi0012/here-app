import SwiftUI

struct RootView: View {
    @EnvironmentObject private var events: AppEventCenter
    @State private var selectedTab: AppTab
    @State private var pendingTab: AppTab?
    @State private var showsDiscardDraftConfirmation = false

    init() {
        #if DEBUG
        let requestedTab = ProcessInfo.processInfo.environment["HERE_START_TAB"]
            .flatMap(AppTab.init(rawValue:))
        _selectedTab = State(initialValue: requestedTab ?? .map)
        #else
        _selectedTab = State(initialValue: .map)
        #endif
    }

    var body: some View {
        TabView(selection: tabSelection) {
            FeedView()
                .tag(AppTab.feed)
                .tabItem {
                    Label("首页", systemImage: "sparkles.tv")
                }

            MapPreviewView()
                .tag(AppTab.map)
                .tabItem {
                    Label("地图", systemImage: "globe.asia.australia")
                }

            PublishView()
                .tag(AppTab.publish)
                .tabItem {
                    Label("发布", systemImage: "plus.circle.fill")
                }

            InboxView()
                .tag(AppTab.inbox)
                .tabItem {
                    Label("消息", systemImage: "message.badge")
                }

            ProfileView()
                .tag(AppTab.profile)
                .tabItem {
                    Label("我", systemImage: "person.crop.circle")
                }
        }
        .overlay(alignment: .top) {
#if DEBUG
            debugLocationPermissionMarker
#endif
        }
        .tint(Color.teal)
        .confirmationDialog("发布内容还没有保存", isPresented: $showsDiscardDraftConfirmation, titleVisibility: .visible) {
            Button("放弃草稿并离开", role: .destructive) {
                events.clearPublishDraft()
                if let pendingTab { selectedTab = pendingTab }
                pendingTab = nil
            }
            Button("继续编辑", role: .cancel) {
                pendingTab = nil
            }
        } message: {
            Text("标题、描述、地点、分类和隐私设置都会保留在当前发布页。确认离开前请检查是否已经发布。")
        }
        .onChange(of: events.requestedTab) { _, rawTab in
            guard let rawTab, let nextTab = AppTab(rawValue: rawTab) else { return }
            requestTabChange(to: nextTab)
            events.clearRequestedTab()
        }
    }

    private var tabSelection: Binding<AppTab> {
        Binding(
            get: { selectedTab },
            set: { nextTab in requestTabChange(to: nextTab) }
        )
    }

    private func requestTabChange(to nextTab: AppTab) {
        guard selectedTab == .publish, nextTab != .publish, events.hasUnsavedPublishDraft else {
            selectedTab = nextTab
            return
        }
        pendingTab = nextTab
        showsDiscardDraftConfirmation = true
    }

#if DEBUG
    @ViewBuilder
    private var debugLocationPermissionMarker: some View {
        let arguments = ProcessInfo.processInfo.arguments
        if arguments.contains("-HereMockLocationDenied") {
            Text("定位兜底模式")
                .font(.caption2)
                .foregroundStyle(.clear)
                .accessibilityIdentifier("map.status.denied")
        } else if arguments.contains("-HereMockLocationAllowed") {
            Text("定位可用模式")
                .font(.caption2)
                .foregroundStyle(.clear)
                .accessibilityIdentifier("map.status.allowed")
        }
    }
#endif
}

private enum AppTab: String {
    case feed
    case map
    case publish
    case inbox
    case profile
}
