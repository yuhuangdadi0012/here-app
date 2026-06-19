import SwiftUI

struct MapPreviewView: View {
    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 16) {
                Text("地图是第一主场")
                    .font(.largeTitle.bold())

                Text("第一阶段先做地点聚合、我的足迹、公开地图和地点内容列表，不做连续轨迹。")
                    .foregroundStyle(.secondary)

                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Color.teal.opacity(0.8), Color.cyan.opacity(0.35)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .overlay(
                        VStack(alignment: .leading, spacing: 10) {
                            Text("深圳南山")
                                .font(.title2.bold())
                                .foregroundStyle(.white)
                            Text("24 个地点聚合点")
                                .foregroundStyle(.white.opacity(0.85))
                        }
                        .padding(20),
                        alignment: .topLeading
                    )
                    .frame(height: 320)

                Spacer()
            }
            .padding(24)
            .navigationTitle("地图")
        }
    }
}

