import SwiftUI

struct RootView: View {
    var body: some View {
        TabView {
            FeedView()
                .tabItem {
                    Label("首页", systemImage: "sparkles.tv")
                }

            MapPreviewView()
                .tabItem {
                    Label("地图", systemImage: "globe.asia.australia")
                }

            PublishView()
                .tabItem {
                    Label("发布", systemImage: "plus.circle.fill")
                }

            InboxView()
                .tabItem {
                    Label("消息", systemImage: "message.badge")
                }

            ProfileView()
                .tabItem {
                    Label("我", systemImage: "person.crop.circle")
                }
        }
        .tint(Color.teal)
    }
}

