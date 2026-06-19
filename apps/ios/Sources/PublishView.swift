import SwiftUI

struct PublishView: View {
    var body: some View {
        NavigationStack {
            List {
                Section("发布内容") {
                    Label("照片或视频", systemImage: "photo.on.rectangle.angled")
                    Label("自动识别或手动选择地点", systemImage: "mappin.and.ellipse")
                    Label("默认不公开，先走审核", systemImage: "lock.shield")
                }

                Section("首版默认策略") {
                    Text("中国地区首发")
                    Text("默认仅自己可见")
                    Text("敏感地点不进入公开附近流")
                }
            }
            .navigationTitle("发布")
        }
    }
}

