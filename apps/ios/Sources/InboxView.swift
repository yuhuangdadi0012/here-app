import SwiftUI

struct InboxView: View {
    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                Image(systemName: "message.badge.waveform")
                    .font(.system(size: 48))
                    .foregroundStyle(.teal)

                Text("消息系统第一阶段")
                    .font(.title2.bold())

                Text("先支持私信文本、分享帖子、分享地点和基础未读状态。")
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)
            }
            .padding(24)
            .navigationTitle("消息")
        }
    }
}

