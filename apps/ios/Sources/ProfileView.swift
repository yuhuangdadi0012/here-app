import SwiftUI

struct ProfileView: View {
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("人生地图")
                            .font(.largeTitle.bold())
                        Text("不是普通个人主页，而是公开回忆与地点聚合页。")
                            .foregroundStyle(.secondary)
                    }

                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .fill(Color.orange.opacity(0.18))
                        .overlay(
                            VStack(alignment: .leading, spacing: 8) {
                                Text("年度统计")
                                    .font(.headline)
                                Text("去过 8 个城市，发布 46 条内容，最常去地点是深圳湾。")
                                    .foregroundStyle(.secondary)
                            }
                            .padding(20),
                            alignment: .topLeading
                        )
                        .frame(height: 180)
                }
                .padding(24)
            }
            .navigationTitle("我")
        }
    }
}

