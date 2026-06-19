import MapKit
import PhotosUI
import SwiftUI
import UIKit

@MainActor
struct PublishView: View {
    @EnvironmentObject private var session: AppSession
    @StateObject private var locationManager = LocationManager()
    @State private var cameraPosition: MapCameraPosition = .region(
        MKCoordinateRegion(center: .init(latitude: 31.2304, longitude: 121.4737), span: .init(latitudeDelta: 0.12, longitudeDelta: 0.12))
    )
    @State private var selectedPhoto: PhotosPickerItem?
    @State private var imageData: Data?
    @State private var caption = ""
    @State private var visibility = "private"
    @State private var shotAt = Date()
    @State private var placeQuery = ""
    @State private var places: [Place] = []
    @State private var selectedPlace: Place?
    @State private var isSearching = false
    @State private var isPublishing = false
    @State private var notice: Notice?

    var body: some View {
        NavigationStack {
            ZStack(alignment: .bottom) {
                Map(position: $cameraPosition) {
                    UserAnnotation()
                    if let selectedPlace,
                       let latitude = selectedPlace.latitude?.value,
                       let longitude = selectedPlace.longitude?.value {
                        Marker(selectedPlace.name, coordinate: .init(latitude: latitude, longitude: longitude))
                            .tint(.orange)
                    }
                }
                .mapStyle(.standard(elevation: .realistic))
                .ignoresSafeArea(edges: .bottom)

                VStack(spacing: 12) {
                    placeSearch
                    Spacer()
                    publishPanel
                }
                .padding(12)
            }
            .navigationTitle("留下这一刻")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { locationManager.requestLocation() } label: { Image(systemName: "location.fill") }
                }
            }
            .task(id: selectedPhoto) { await loadPhoto() }
            .task(id: placeQuery) { await searchPlaces() }
            .onChange(of: locationManager.location) { _, location in
                guard let coordinate = location?.coordinate else { return }
                cameraPosition = .region(.init(center: coordinate, span: .init(latitudeDelta: 0.06, longitudeDelta: 0.06)))
                Task { await loadNearbyPlaces(coordinate) }
            }
            .alert(item: $notice) { notice in
                Alert(title: Text(notice.title), message: Text(notice.message), dismissButton: .default(Text("知道了")))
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
            }
        }
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    @MainActor
    private var publishPanel: some View {
        let previewData = imageData
        return ScrollView {
            VStack(alignment: .leading, spacing: 13) {
                HStack(spacing: 12) {
                    PhotosPicker(selection: $selectedPhoto, matching: .images) {
                        Group {
                            if let previewData, let image = UIImage(data: previewData) {
                                Image(uiImage: image).resizable().scaledToFill()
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
                        TextField("这一刻发生了什么？", text: $caption, axis: .vertical)
                            .lineLimit(2...4)
                            .textFieldStyle(.roundedBorder)
                        DatePicker("拍摄时间", selection: $shotAt, in: ...Date(), displayedComponents: [.date, .hourAndMinute])
                            .font(.subheadline)
                    }
                }

                HStack {
                    Label(selectedPlace?.name ?? "请先选择地图地点", systemImage: "mappin.and.ellipse")
                        .font(.subheadline.bold()).lineLimit(1)
                    Spacer()
                    Picker("可见范围", selection: $visibility) {
                        Text("仅自己").tag("private")
                        Text("公开审核").tag("public")
                    }
                    .pickerStyle(.menu)
                }

                Button { Task { await publish() } } label: {
                    Group {
                        if isPublishing { ProgressView().tint(.white) }
                        else { Label("发布到这个时间和地点", systemImage: "paperplane.fill").fontWeight(.bold) }
                    }
                    .frame(maxWidth: .infinity).frame(height: 48)
                }
                .buttonStyle(.borderedProminent)
                .tint(.teal)
                .disabled(imageData == nil || selectedPlace == nil || caption.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isPublishing)
            }
            .padding(15)
        }
        .frame(maxHeight: 285)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
    }

    private func choose(_ place: Place) {
        selectedPlace = place
        placeQuery = place.name
        places = []
        guard let lat = place.latitude?.value, let lon = place.longitude?.value else { return }
        withAnimation(.easeInOut(duration: 0.5)) {
            cameraPosition = .region(.init(center: .init(latitude: lat, longitude: lon), span: .init(latitudeDelta: 0.025, longitudeDelta: 0.025)))
        }
    }

    private func loadPhoto() async {
        guard let selectedPhoto,
              let originalData = try? await selectedPhoto.loadTransferable(type: Data.self),
              let image = UIImage(data: originalData) else { return }
        imageData = image.hereUploadData()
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
        guard let token = session.accessToken, let imageData, let selectedPlace else { return }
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
                placeId: selectedPlace.id,
                shotAt: shotAt
            )
            notice = Notice(
                title: "已经留在这里",
                message: post.status == "pending_review" ? "公开内容已提交审核，拍摄日期会保留。" : "这段回忆目前仅你可见。"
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
        shotAt = Date()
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
