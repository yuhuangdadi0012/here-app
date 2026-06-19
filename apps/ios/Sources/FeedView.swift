import SwiftUI

struct FeedView: View {
    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.06, green: 0.22, blue: 0.28),
                    Color(red: 0.08, green: 0.38, blue: 0.41),
                    Color(red: 0.95, green: 0.56, blue: 0.26)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            VStack(alignment: .leading, spacing: 18) {
                Text("Here")
                    .font(.system(size: 38, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)

                Text("把照片和视频留在地图上，让用户通过地点、时间和朋友重新看见过去。")
                    .font(.title3)
                    .foregroundStyle(.white.opacity(0.88))

                VStack(alignment: .leading, spacing: 12) {
                    FeedCard(title: "推荐", subtitle: "根据地点、兴趣与热度混排")
                    FeedCard(title: "附近", subtitle: "按当前位置查看今天与历史内容")
                    FeedCard(title: "关注", subtitle: "关注的人与公开人生地图")
                }

                Spacer()
            }
            .padding(24)
        }
    }
}

private struct FeedCard: View {
    let title: String
    let subtitle: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.headline)
                .foregroundStyle(Color(red: 0.06, green: 0.22, blue: 0.28))

            Text(subtitle)
                .font(.subheadline)
                .foregroundStyle(Color(red: 0.23, green: 0.31, blue: 0.33))
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.white.opacity(0.88), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}

