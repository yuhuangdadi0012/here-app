import SwiftUI

struct ProfileView: View {
    @EnvironmentObject private var session: AppSession

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    HStack(spacing: 14) {
                        Circle()
                            .fill(Color.teal.gradient)
                            .frame(width: 72, height: 72)
                            .overlay {
                                Text(String(session.user?.nickname.prefix(1) ?? "H"))
                                    .font(.title.bold())
                                    .foregroundStyle(.white)
                            }
                        VStack(alignment: .leading, spacing: 4) {
                            Text(session.user?.nickname ?? "Here 用户")
                                .font(.title2.bold())
                            Text(session.user?.email ?? "")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        Text("人生地图")
                            .font(.largeTitle.bold())
                        Text("你去过的地方，会慢慢长成一张只属于你的地图。")
                            .foregroundStyle(.secondary)
                    }

                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .fill(Color.orange.opacity(0.18))
                        .overlay(
                            VStack(alignment: .leading, spacing: 8) {
                                Text("从第一段回忆开始")
                                    .font(.headline)
                                Text("发布照片并选择地点后，这里会显示城市、地点和年度回忆统计。")
                                    .foregroundStyle(.secondary)
                            }
                            .padding(20),
                            alignment: .topLeading
                        )
                        .frame(height: 160)

                    Button(role: .destructive) {
                        session.logout()
                    } label: {
                        Label("退出登录", systemImage: "rectangle.portrait.and.arrow.right")
                    }
                    .buttonStyle(.bordered)
                }
                .padding(24)
            }
            .navigationTitle("我")
        }
    }
}
