import SwiftUI

struct RootView: View {
    @State private var selectedTab: AppTab

    init() {
        #if DEBUG
        let requestedTab = ProcessInfo.processInfo.environment["HERE_START_TAB"]
            .flatMap(AppTab.init(rawValue:))
        _selectedTab = State(initialValue: requestedTab ?? .feed)
        #else
        _selectedTab = State(initialValue: .feed)
        #endif
    }

    var body: some View {
        TabView(selection: $selectedTab) {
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
        .tint(Color.teal)
    }
}

private enum AppTab: String {
    case feed
    case map
    case publish
    case inbox
    case profile
}
