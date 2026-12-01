import AVFoundation
import MapKit
import PhotosUI
import SwiftUI
import UIKit
import UniformTypeIdentifiers

@MainActor
struct PublishView: View {
    @EnvironmentObject private var session: AppSession
    @EnvironmentObject private var events: AppEventCenter
    @StateObject private var locationManager = LocationManager()
    @State private var cameraPosition: MapCameraPosition = .region(
        MKCoordinateRegion(center: .init(latitude: 31.2304, longitude: 121.4737), span: .init(latitudeDelta: 0.12, longitudeDelta: 0.12))
    )
    @State private var selectedMedia: PhotosPickerItem?
    @State private var mediaData: Data?
    @State private var mediaKind = MediaKind.photo
    @State private var caption = ""
    @State private var visibility = "private"
    @State private var contentType = "daily"
    @State private var locationVisibilityMode = "precise"
    @State private var shotAt = Date()
    @State private var placeQuery = ""
    @State private var places: [Place] = []
    @State private var selectedPlace: Place?
    @State private var droppedCoordinate: CLLocationCoordinate2D?
    @State private var isPanelExpanded = false
    @State private var isSearching = false
    @State private var isPublishing = false
    @State private var publishRequestId = UUID()
    @State private var uploadProgress = 0.0
    @State private var uploadPhase = "准备上传"
    @State private var lastUploadError: String?
    @State private var publishedPost: PostSummary?
    @State private var notice: Notice?
    @State private var accessQuestion = ""
    @State private var accessAnswer = ""
    @State private var friends: [SocialUser] = []
    @State private var selectedViewerIds = Set<UUID>()

    var body: some View {
        NavigationStack {
            ZStack(alignment: .bottom) {
                MapReader { proxy in
                    Map(position: $cameraPosition) {
                        UserAnnotation()
                        if let selectedPlace,
                           let latitude = selectedPlace.latitude?.value,
                           let longitude = selectedPlace.longitude?.value {
                            Marker(selectedPlace.name, coordinate: .init(latitude: latitude, longitude: longitude))
                                .tint(.orange)
                        } else if let droppedCoordinate {
                            Annotation("地图选点", coordinate: droppedCoordinate, anchor: .bottom) {
                                VStack(spacing: 5) {
                                    Image(systemName: "mappin.circle.fill")
                                        .font(.largeTitle)
                                        .foregroundStyle(.orange, .white)
                                    Text("发布到这里")
                                        .font(.caption2.bold())
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 4)
                                        .background(.ultraThinMaterial, in: Capsule())
                                }
                            }
                        }
                    }
                    .mapStyle(.standard(elevation: .realistic))
                    .onTapGesture { point in
                        if let coordinate = proxy.convert(point, from: .local) {
                            droppedCoordinate = coordinate
                            selectedPlace = nil
                            places = []
                            placeQuery = ""
                            fitPublishMap(to: coordinate)
                            withAnimation(.snappy) { isPanelExpanded = false }
                        }
                    }
                }

                VStack(spacing: 12) {
                    placeSearch
                    Spacer()
                    if isPanelExpanded {
                        publishPanel
                    } else {
                        collapsedPanel
                    }
                }
                .padding(12)
            }
            .navigationTitle("留下这一刻")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        events.requestTab("map")
                    } label: {
                        Label("回到地图", systemImage: "map")
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { locationManager.requestLocation() } label: { Image(systemName: "location.fill") }
                }
            }
            .task(id: selectedMedia) { await loadMedia() }
            .task(id: placeQuery) { await searchPlaces() }
            .task {
                locationManager.requestLocation()
                if let token = session.accessToken { friends = (try? await APIClient.shared.socialUsers(token: token, kind: "following")) ?? [] }
            }
            .onChange(of: draftFingerprint) { _, _ in updateDraftState() }
            .onChange(of: locationManager.location) { _, location in
                guard let coordinate = location?.coordinate else { return }
                if let selectedCoordinate {
                    fitPublishMap(to: selectedCoordinate)
                } else {
                    cameraPosition = .region(.init(center: coordinate, span: .init(latitudeDelta: 0.06, longitudeDelta: 0.06)))
                }
                Task { await loadNearbyPlaces(coordinate) }
            }
            .alert(item: $notice) { notice in
                Alert(title: Text(notice.title), message: Text(notice.message), dismissButton: .default(Text("知道了")))
            }
            .fullScreenCover(item: $publishedPost) { post in
                PostDetailView(post: post).environmentObject(session)
            }
        }
    }

    private var placeSearch: some View {
        VStack(spacing: 0) {
            HStack {
                Image(systemName: "magnifyingglass")
                TextField("搜索精确地址、建筑、学校或景点", text: $placeQuery)
                    .textInputAutocapitalization(.never)
                if isSearching { ProgressView() }
                if selectedPlace != nil {
                    Button { selectedPlace = nil; placeQuery = "" } label: { Image(systemName: "xmark.circle.fill") }
                } else if droppedCoordinate != nil {
                    Button { droppedCoordinate = nil } label: { Image(systemName: "xmark.circle.fill") }
                }
            }
            .padding(.horizontal, 14)
            .frame(height: 48)

            if selectedPlace == nil && !places.isEmpty {
                Divider()
                VStack(spacing: 0) {
                    ForEach(places.prefix(5)) { place in
                        Button { choose(place) } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(place.name).font(.subheadline.bold())
                                    Text(place.subtitle.isEmpty ? (place.address ?? "中国") : place.subtitle)
                                        .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                                }
                                Spacer()
                                Image(systemName: "mappin.circle.fill").foregroundStyle(.teal)
                            }
                            .padding(11)
                        }
                        .buttonStyle(.plain)
                    }
                }
            } else if let selectedPlace {
                Divider()
                HStack {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(.teal)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(selectedPlace.name).font(.subheadline.bold())
                        Text([selectedPlace.district, selectedPlace.address].compactMap { $0 }.joined(separator: " · "))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Text("精确地点").font(.caption2.bold()).foregroundStyle(.orange)
                }
                .padding(11)
            } else if let droppedCoordinate {
                Divider()
                HStack {
                    Image(systemName: "mappin.circle.fill").foregroundStyle(.orange)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("地图选点").font(.subheadline.bold())
                        Text(String(format: "%.5f, %.5f", droppedCoordinate.latitude, droppedCoordinate.longitude))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Text("临时地点").font(.caption2.bold()).foregroundStyle(.orange)
                }
                .padding(11)
            }
        }
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private var collapsedPanel: some View {
        Button {
            withAnimation(.snappy) { isPanelExpanded = true }
        } label: {
            HStack(spacing: 12) {
                Capsule()
                    .fill(.secondary.opacity(0.38))
                    .frame(width: 34, height: 4)
                    .rotationEffect(.degrees(90))
                VStack(alignment: .leading, spacing: 4) {
                    Text(selectedPlace?.name ?? (droppedCoordinate == nil ? "先在地图上选地点" : "已选择地图位置"))
                        .font(.headline)
                        .lineLimit(1)
                    Text(mediaData == nil ? "点地图或搜索地点，然后展开补照片和文字" : "已选媒体，展开完成发布")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer()
                Image(systemName: "chevron.up")
                    .font(.headline)
                    .foregroundStyle(.teal)
            }
            .padding(15)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        }
        .buttonStyle(.plain)
        .padding(.bottom, 24)
    }

    @MainActor
    private var publishPanel: some View {
        let previewData = mediaData
        let previewKind = mediaKind
        return ScrollView {
            VStack(alignment: .leading, spacing: 13) {
                HStack {
                    Capsule()
                        .fill(.secondary.opacity(0.42))
                        .frame(width: 42, height: 5)
                    Spacer()
                    Button {
                        withAnimation(.snappy) { isPanelExpanded = false }
                    } label: {
                        Image(systemName: "chevron.down")
                            .font(.headline)
                            .frame(width: 34, height: 30)
                    }
                    .buttonStyle(.plain)
                }

                HStack(spacing: 12) {
                    PhotosPicker(selection: $selectedMedia, matching: .any(of: [.images, .videos])) {
                        Group {
                            if previewKind == .photo, let previewData, let image = UIImage(data: previewData) {
                                Image(uiImage: image).resizable().scaledToFill()
                            } else if previewKind == .video, previewData != nil {
                                LinearGradient(colors: [.black, .teal], startPoint: .top, endPoint: .bottom)
                                    .overlay { Image(systemName: "play.rectangle.fill").font(.largeTitle).foregroundStyle(.white) }
                            } else {
                                Color.teal.opacity(0.18)
                                    .overlay { Image(systemName: "photo.badge.plus").font(.title2) }
                            }
                        }
                        .frame(width: 92, height: 112)
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    }
                    .buttonStyle(.plain)

                    VStack(alignment: .leading, spacing: 8) {
                        TextField("这一刻发生了什么？", text: draftCaptionBinding, axis: .vertical)
                            .lineLimit(2...4)
                            .textFieldStyle(.roundedBorder)
                        DatePicker("拍摄时间", selection: $shotAt, in: ...Date(), displayedComponents: [.date, .hourAndMinute])
                            .font(.subheadline)
                    }
                }

                HStack {
                    Label(selectedPlace?.name ?? (droppedCoordinate == nil ? "请先选择地图地点" : "地图选点"), systemImage: "mappin.and.ellipse")
                        .font(.subheadline.bold()).lineLimit(1)
                    Spacer()
                    Text("内容分类")
                        .font(.caption.bold())
                        .accessibilityIdentifier("publish.contentType.label")
                    Picker("内容分类", selection: $contentType) {
                        Text("旅行").tag("travel")
                        Text("日常").tag("daily")
                        Text("学校").tag("school")
                        Text("公司").tag("company")
                        Text("餐厅").tag("restaurant")
                        Text("景点").tag("scenic")
                        Text("活动").tag("activity")
                        Text("其他").tag("other")
                    }
                    .pickerStyle(.menu)
                    .accessibilityIdentifier("publish.contentType.picker")
                }

                HStack {
                    Picker("位置显示", selection: $locationVisibilityMode) {
                        Text("精准位置").tag("precise")
                        Text("模糊位置").tag("fuzzy")
                        Text("隐藏地图坐标").tag("hidden")
                    }
                    .pickerStyle(.segmented)
                }
                Text("隐私提示：Here 不会默认公开你的实时精准位置；公开内容可选择模糊位置，敏感地点也会自动保护。")
                    .font(.caption2)
                    .foregroundStyle(.secondary)

                HStack {
                    Label(visibilityLabel, systemImage: "eye")
                        .font(.subheadline.bold())
                    Spacer()
                    Text("可见范围")
                        .font(.caption.bold())
                        .accessibilityIdentifier("publish.visibility.label")
                    Picker("可见范围", selection: $visibility) {
                        Text("仅自己").tag("private")
                        Text("好友").tag("friends")
                        Text("公开审核").tag("public")
                        Text("回答问题查看").tag("answer_required")
                        Text("指定谁可看").tag("selected_friends")
                    }
                    .pickerStyle(.menu)
                    .accessibilityIdentifier("publish.visibility.picker")
                }

                if visibility == "answer_required" {
                    TextField("设置问题，例如：班主任的名字", text: $accessQuestion).textFieldStyle(.roundedBorder)
                    SecureField("正确答案", text: $accessAnswer).textFieldStyle(.roundedBorder)
                } else if visibility == "selected_friends" {
                    Menu {
                        ForEach(friends) { friend in
                            Button {
                                if selectedViewerIds.contains(friend.id) { selectedViewerIds.remove(friend.id) } else { selectedViewerIds.insert(friend.id) }
                            } label: { Label(friend.nickname, systemImage: selectedViewerIds.contains(friend.id) ? "checkmark.circle.fill" : "circle") }
                        }
                    } label: {
                        Label(selectedViewerIds.isEmpty ? "选择可查看的人" : "已选择 \(selectedViewerIds.count) 人", systemImage: "person.2.fill")
                    }
                }

                uploadStatus

                Button { Task { await publish() } } label: {
                    Group {
                        if isPublishing { ProgressView().tint(.white) }
                        else { Label("发布到这个时间和地点", systemImage: "paperplane.fill").fontWeight(.bold) }
                    }
                    .frame(maxWidth: .infinity).frame(height: 48)
                }
                .buttonStyle(.borderedProminent)
                .tint(.teal)
                .disabled(mediaData == nil || (selectedPlace == nil && droppedCoordinate == nil) || caption.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isPublishing || (visibility == "answer_required" && (accessQuestion.isEmpty || accessAnswer.isEmpty)) || (visibility == "selected_friends" && selectedViewerIds.isEmpty))

                if lastUploadError != nil {
                    Button { Task { await publish() } } label: {
                        Label("重试上传，保留当前内容", systemImage: "arrow.clockwise")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .disabled(isPublishing)
                }
            }
            .padding(15)
        }
        .frame(maxHeight: 330)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .accessibilityIdentifier("publish.panel")
        .gesture(
            DragGesture(minimumDistance: 16).onEnded { value in
                if value.translation.height > 42 {
                    withAnimation(.snappy) { isPanelExpanded = false }
                }
            }
        )
        .padding(.bottom, 92)
    }

    private func choose(_ place: Place) {
        selectedPlace = place
        droppedCoordinate = nil
        placeQuery = place.name
        places = []
        guard let lat = place.latitude?.value, let lon = place.longitude?.value else { return }
        fitPublishMap(to: .init(latitude: lat, longitude: lon))
    }

    private var selectedCoordinate: CLLocationCoordinate2D? {
        if let selectedPlace,
           let latitude = selectedPlace.latitude?.value,
           let longitude = selectedPlace.longitude?.value {
            return .init(latitude: latitude, longitude: longitude)
        }
        return droppedCoordinate
    }

    private func fitPublishMap(to coordinate: CLLocationCoordinate2D) {
        guard let current = locationManager.location?.coordinate else {
            withAnimation(.easeInOut(duration: 0.5)) {
                cameraPosition = .region(.init(center: coordinate, span: .init(latitudeDelta: 0.05, longitudeDelta: 0.05)))
            }
            return
        }
        let latRange = abs(current.latitude - coordinate.latitude)
        let lonRange = abs(current.longitude - coordinate.longitude)
        let span = MKCoordinateSpan(
            latitudeDelta: max(0.05, latRange * 1.8),
            longitudeDelta: max(0.05, lonRange * 1.8)
        )
        withAnimation(.easeInOut(duration: 0.5)) {
            cameraPosition = .region(.init(
                center: .init(
                    latitude: (current.latitude + coordinate.latitude) / 2,
                    longitude: (current.longitude + coordinate.longitude) / 2
                ),
                span: span
            ))
        }
    }

    private func loadMedia() async {
        guard let selectedMedia,
              let originalData = try? await selectedMedia.loadTransferable(type: Data.self) else { return }
        lastUploadError = nil
        let isVideo = selectedMedia.supportedContentTypes.contains { $0.conforms(to: .movie) }
        if isVideo {
            guard originalData.count <= 100 * 1024 * 1024 else {
                notice = Notice(title: "视频太大", message: "首版支持 100MB 以内的短视频。")
                self.selectedMedia = nil
                return
            }
            if let seconds = await videoDurationSeconds(for: originalData), seconds > 5 * 60 {
                notice = Notice(title: "视频太长", message: "首版支持 5 分钟以内的视频，避免弱网下上传失败。")
                self.selectedMedia = nil
                return
            }
            mediaKind = .video
            mediaData = originalData
            uploadPhase = "视频已选择，发布后会进入转码处理"
        } else if let image = UIImage(data: originalData) {
            mediaKind = .photo
            mediaData = image.hereUploadData()
            uploadPhase = "照片已压缩，准备上传"
        }
        updateDraftState()
    }

    private func searchPlaces() async {
        let query = placeQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard selectedPlace == nil, !query.isEmpty else { return }
        try? await Task.sleep(for: .milliseconds(350))
        guard !Task.isCancelled else { return }
        isSearching = true
        defer { isSearching = false }
        places = (try? await APIClient.shared.searchPlaces(query: query)) ?? []
    }

    private func loadNearbyPlaces(_ coordinate: CLLocationCoordinate2D) async {
        places = (try? await APIClient.shared.nearbyPlaces(latitude: coordinate.latitude, longitude: coordinate.longitude, radiusKm: 5)) ?? []
    }

    private func publish() async {
        guard !isPublishing, let token = session.accessToken, let mediaData else { return }
        isPublishing = true
        lastUploadError = nil
        uploadProgress = 0.03
        uploadPhase = "正在确认地点"
        defer { isPublishing = false }
        do {
            let place = try await resolvedPlace(token: token)
            uploadPhase = mediaKind == .video ? "正在上传视频，完成后会自动处理封面" : "正在上传照片"
            let post = try await APIClient.shared.createPost(
                token: token,
                publishRequestId: publishRequestId,
                mediaData: mediaData,
                mimeType: mediaKind == .video ? "video/mp4" : "image/jpeg",
                fileName: mediaKind == .video ? "here-moment.mp4" : "here-memory.jpg",
                mediaType: mediaKind.rawValue,
                description: caption,
                visibility: visibility,
                placeId: place.id,
                shotAt: shotAt,
                accessQuestion: visibility == "answer_required" ? accessQuestion : nil,
                accessAnswer: visibility == "answer_required" ? accessAnswer : nil,
                selectedViewerIds: Array(selectedViewerIds),
                contentType: contentType,
                locationVisibilityMode: locationVisibilityMode,
                onProgress: { progress in
                    uploadProgress = progress
                    if progress > 0.92 {
                        uploadPhase = mediaKind == .video ? "上传完成，正在提交视频处理任务" : "上传完成，正在保存到地点"
                    }
                }
            )
            uploadProgress = 1
            uploadPhase = post.mediaAssets.first?.status == "processing" || mediaKind == .video ? "视频已进入后台处理" : "发布完成"
            events.notifyContentChanged()
            events.clearPublishDraft()
            publishedPost = post
            notice = Notice(
                title: "已经留在这里",
                message: post.status == "pending_review"
                    ? "公开内容已提交审核，视频会在后台生成封面与流媒体版本。"
                    : "这段回忆目前仅你可见。"
            )
            resetForm()
        } catch {
            uploadPhase = "上传失败"
            lastUploadError = error.localizedDescription
            notice = Notice(title: "发布没有完成", message: error.localizedDescription)
        }
    }

    private func resetForm() {
        publishRequestId = UUID()
        selectedMedia = nil
        mediaData = nil
        mediaKind = .photo
        caption = ""
        placeQuery = ""
        places = []
        selectedPlace = nil
        droppedCoordinate = nil
        isPanelExpanded = false
        visibility = "private"
        contentType = "daily"
        locationVisibilityMode = "precise"
        accessQuestion = ""
        accessAnswer = ""
        selectedViewerIds = []
        shotAt = Date()
        uploadProgress = 0
        uploadPhase = "准备上传"
        lastUploadError = nil
        events.clearPublishDraft()
    }

    private struct Notice: Identifiable {
        let id = UUID()
        let title: String
        let message: String
    }

    private enum MediaKind: String {
        case photo
        case video
    }

    private var uploadStatus: some View {
        VStack(alignment: .leading, spacing: 7) {
            if isPublishing {
                ProgressView(value: uploadProgress)
                    .tint(.teal)
                HStack {
                    Text(uploadPhase)
                    Spacer()
                    Text("\(Int(uploadProgress * 100))%")
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            } else if let lastUploadError {
                Label(lastUploadError, systemImage: "exclamationmark.triangle.fill")
                    .font(.caption)
                    .foregroundStyle(.red)
            } else if mediaKind == .video, mediaData != nil {
                Label("视频发布后会显示上传进度，并进入后台 processing 状态生成封面。首版支持 5 分钟 / 100MB 内短视频。", systemImage: "video.badge.ellipsis")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            if isPublishing {
                Label("网络慢时请保持页面打开；失败后草稿会保留，可直接重试。", systemImage: "wifi.exclamationmark")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var draftFingerprint: String {
        [
            mediaData == nil ? "no-media" : "\(mediaKind.rawValue)-\(mediaData?.count ?? 0)",
            caption,
            selectedPlace?.id.uuidString ?? "",
            droppedCoordinate.map { "\($0.latitude),\($0.longitude)" } ?? "",
            visibility,
            contentType,
            locationVisibilityMode,
            accessQuestion,
            accessAnswer,
            selectedViewerIds.map(\.uuidString).sorted().joined(separator: ",")
        ].joined(separator: "|")
    }

    private var hasUnsavedDraft: Bool {
        mediaData != nil
            || !caption.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || selectedPlace != nil
            || droppedCoordinate != nil
            || visibility != "private"
            || contentType != "daily"
            || locationVisibilityMode != "precise"
            || !accessQuestion.isEmpty
            || !accessAnswer.isEmpty
            || !selectedViewerIds.isEmpty
    }

    private func updateDraftState() {
        events.hasUnsavedPublishDraft = hasUnsavedDraft && !isPublishing
    }

    private func videoDurationSeconds(for data: Data) async -> Double? {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("here-video-duration-\(UUID().uuidString).mp4")
        do {
            try data.write(to: url, options: .atomic)
            defer { try? FileManager.default.removeItem(at: url) }
            let asset = AVURLAsset(url: url)
            let duration = try await asset.load(.duration)
            let seconds = CMTimeGetSeconds(duration)
            return seconds.isFinite ? seconds : nil
        } catch {
            return nil
        }
    }

    private var draftCaptionBinding: Binding<String> {
        Binding(
            get: { caption },
            set: { newValue in
                caption = newValue
                updateDraftState()
            }
        )
    }

    private var visibilityLabel: String {
        switch visibility {
        case "public": "公开"
        case "friends": "好友可见"
        case "answer_required": "回答问题查看"
        case "selected_friends": "指定谁可看"
        default: "仅自己可见"
        }
    }

    private func resolvedPlace(token: String) async throws -> Place {
        if let selectedPlace { return selectedPlace }
        guard let droppedCoordinate else { throw APIError.server("请先在地图上选择一个地点。") }
        return try await APIClient.shared.createCustomPlace(
            token: token,
            name: "地图选点",
            latitude: droppedCoordinate.latitude,
            longitude: droppedCoordinate.longitude
        )
    }
}

private extension UIImage {
    func hereUploadData() -> Data? {
        let maxDimension: CGFloat = 2_400
        let scale = min(1, maxDimension / max(size.width, size.height))
        let targetSize = CGSize(width: size.width * scale, height: size.height * scale)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let resized = UIGraphicsImageRenderer(size: targetSize, format: format).image { _ in
            draw(in: CGRect(origin: .zero, size: targetSize))
        }
        return resized.jpegData(compressionQuality: 0.82)
    }
}
