import PhotosUI
import SwiftUI
import UIKit

@MainActor
struct PublishView: View {
    @EnvironmentObject private var session: AppSession
    @State private var selectedPhoto: PhotosPickerItem?
    @State private var imageData: Data?
    @State private var caption = ""
    @State private var visibility = "private"
    @State private var placeQuery = ""
    @State private var places: [Place] = []
    @State private var selectedPlace: Place?
    @State private var isSearching = false
    @State private var isPublishing = false
    @State private var notice: Notice?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    photoPicker
                    memorySection
                    placeSection
                    privacySection
                    publishButton
                }
                .padding(20)
            }
            .background(Color(red: 0.95, green: 0.96, blue: 0.92))
            .navigationTitle("留下这一刻")
            .navigationBarTitleDisplayMode(.inline)
            .task(id: selectedPhoto) { await loadPhoto() }
            .task(id: placeQuery) { await searchPlaces() }
            .alert(item: $notice) { notice in
                Alert(title: Text(notice.title), message: Text(notice.message), dismissButton: .default(Text("知道了")))
            }
        }
    }

    @MainActor
    private var photoPicker: some View {
        let previewData = imageData
        return PhotosPicker(selection: $selectedPhoto, matching: .images) {
            ZStack {
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .fill(Color(red: 0.07, green: 0.31, blue: 0.34))
                    .frame(height: 280)

                if let previewData, let previewImage = UIImage(data: previewData) {
                    Image(uiImage: previewImage)
                        .resizable()
                        .scaledToFill()
                        .frame(maxWidth: .infinity, maxHeight: 280)
                        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
                        .overlay(alignment: .bottomTrailing) {
                            Label("更换", systemImage: "photo.badge.plus")
                                .font(.caption.bold())
                                .padding(10)
                                .background(.ultraThinMaterial, in: Capsule())
                                .padding(12)
                        }
                } else {
                    VStack(spacing: 12) {
                        Image(systemName: "photo.on.rectangle.angled")
                            .font(.system(size: 44))
                        Text("从相册选择一张照片")
                            .font(.headline)
                        Text("我们会压缩副本，原图不会被修改")
                            .font(.caption)
                            .foregroundStyle(.white.opacity(0.7))
                    }
                    .foregroundStyle(.white)
                }
            }
        }
        .buttonStyle(.plain)
    }

    private var memorySection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("这段回忆", systemImage: "text.quote")
                .font(.headline)
            TextEditor(text: $caption)
                .frame(minHeight: 90)
                .padding(10)
                .scrollContentBackground(.hidden)
                .background(.white.opacity(0.8), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay(alignment: .topLeading) {
                    if caption.isEmpty {
                        Text("写下当时发生了什么……")
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 18)
                            .allowsHitTesting(false)
                    }
                }
        }
    }

    private var placeSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("发生在哪里", systemImage: "mappin.and.ellipse")
                .font(.headline)

            HStack {
                Image(systemName: "magnifyingglass")
                TextField("搜索地点，例如：故宫", text: $placeQuery)
                    .textInputAutocapitalization(.never)
                if isSearching { ProgressView() }
            }
            .padding(.horizontal, 14)
            .frame(height: 48)
            .background(.white.opacity(0.8), in: RoundedRectangle(cornerRadius: 16, style: .continuous))

            if let selectedPlace {
                HStack {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(.teal)
                    VStack(alignment: .leading) {
                        Text(selectedPlace.name).fontWeight(.semibold)
                        Text(selectedPlace.subtitle).font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("重选") { self.selectedPlace = nil }
                        .font(.caption)
                }
                .padding(14)
                .background(Color.teal.opacity(0.12), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            } else if !places.isEmpty {
                VStack(spacing: 0) {
                    ForEach(places.prefix(5)) { place in
                        Button {
                            selectedPlace = place
                            placeQuery = place.name
                            places = []
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(place.name).foregroundStyle(.primary)
                                    Text(place.subtitle).font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Image(systemName: "chevron.right").foregroundStyle(.tertiary)
                            }
                            .padding(12)
                        }
                        .buttonStyle(.plain)
                        Divider()
                    }
                }
                .background(.white.opacity(0.72), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
        }
    }

    private var privacySection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("谁可以看到", systemImage: "lock.shield")
                .font(.headline)
            Picker("可见范围", selection: $visibility) {
                Text("仅自己").tag("private")
                Text("所有人（需审核）").tag("public")
            }
            .pickerStyle(.segmented)
        }
    }

    private var publishButton: some View {
        Button {
            Task { await publish() }
        } label: {
            Group {
                if isPublishing { ProgressView().tint(.white) }
                else { Label("发布到这里", systemImage: "paperplane.fill").fontWeight(.bold) }
            }
            .frame(maxWidth: .infinity)
            .frame(height: 54)
        }
        .buttonStyle(.borderedProminent)
        .tint(Color(red: 0.03, green: 0.40, blue: 0.38))
        .disabled(imageData == nil || selectedPlace == nil || caption.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isPublishing)
    }

    @MainActor
    private func loadPhoto() async {
        guard let selectedPhoto,
              let originalData = try? await selectedPhoto.loadTransferable(type: Data.self),
              let image = UIImage(data: originalData) else { return }
        imageData = image.hereUploadData()
    }

    @MainActor
    private func searchPlaces() async {
        let query = placeQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard selectedPlace == nil, !query.isEmpty else { return }
        try? await Task.sleep(for: .milliseconds(350))
        guard !Task.isCancelled else { return }
        isSearching = true
        defer { isSearching = false }
        places = (try? await APIClient.shared.searchPlaces(query: query)) ?? []
    }

    @MainActor
    private func publish() async {
        guard let token = session.accessToken,
              let imageData,
              let selectedPlace else { return }
        isPublishing = true
        defer { isPublishing = false }

        do {
            let post = try await APIClient.shared.createPost(
                token: token,
                imageData: imageData,
                mimeType: "image/jpeg",
                fileName: "here-memory.jpg",
                description: caption,
                visibility: visibility,
                placeId: selectedPlace.id
            )
            notice = Notice(
                title: "已经留在这里",
                message: post.status == "pending_review" ? "公开内容已提交审核。" : "这段回忆目前仅你可见。"
            )
            resetForm()
        } catch {
            notice = Notice(title: "发布没有完成", message: error.localizedDescription)
        }
    }

    private func resetForm() {
        selectedPhoto = nil
        imageData = nil
        caption = ""
        placeQuery = ""
        places = []
        selectedPlace = nil
        visibility = "private"
    }

    private struct Notice: Identifiable {
        let id = UUID()
        let title: String
        let message: String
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
