import CoreLocation
import MapKit
import SwiftUI

struct MapPreviewView: View {
    @EnvironmentObject private var session: AppSession
    @StateObject private var locationManager = LocationManager()
    @State private var cameraPosition: MapCameraPosition = .region(
        MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: 31.2304, longitude: 121.4737),
            span: MKCoordinateSpan(latitudeDelta: 8, longitudeDelta: 8)
        )
    )
    @State private var posts: [PostSummary] = []
    @State private var places: [Place] = []
    @State private var searchText = ""
    @State private var selectedPost: PostSummary?
    @State private var selectedLocation: LocationSelection?
    @State private var isLoading = false
    @State private var usesSatellite = false
    @State private var radiusKm = 10.0
    @State private var timeRange = "all"
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            ZStack(alignment: .bottom) {
                styledMap
                nearbyPanel
            }
            .navigationTitle("附近现场")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $searchText, prompt: "搜索城市、精确地点或地址")
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button {
                        usesSatellite.toggle()
                    } label: {
                        Image(systemName: usesSatellite ? "map.fill" : "square.3.layers.3d")
                    }
                    Button {
                        locationManager.requestLocation()
                    } label: {
                        Image(systemName: "location.fill")
                    }
                }
            }
            .task {
                await loadNearby(latitude: 31.2304, longitude: 121.4737)
#if DEBUG
                if let qaQuery = ProcessInfo.processInfo.environment["HERE_QA_PLACE_QUERY"],
                   let results = try? await APIClient.shared.searchPlaces(query: qaQuery),
                   let place = results.first {
                    selectedLocation = LocationSelection(place: place, posts: posts)
                }
#endif
            }
            .task(id: searchText) {
                let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !query.isEmpty else { places = []; return }
                try? await Task.sleep(for: .milliseconds(350))
                guard !Task.isCancelled else { return }
                places = (try? await APIClient.shared.searchPlaces(query: query)) ?? []
                if let first = places.first { focus(on: first) }
            }
            .onChange(of: locationManager.location) { _, location in
                guard let coordinate = location?.coordinate else { return }
                cameraPosition = .region(
                    MKCoordinateRegion(center: coordinate, span: .init(latitudeDelta: 0.18, longitudeDelta: 0.18))
                )
                Task { await loadNearby(latitude: coordinate.latitude, longitude: coordinate.longitude) }
            }
            .onChange(of: radiusKm) { _, _ in Task { await reloadNearby() } }
            .onChange(of: timeRange) { _, _ in Task { await reloadNearby() } }
            .fullScreenCover(item: $selectedPost) { post in
                PostDetailView(post: post).environmentObject(session)
            }
            .sheet(item: $selectedLocation) { location in
                LocationDetailView(location: location).environmentObject(session)
            }
        }
    }

    @ViewBuilder
    private var styledMap: some View {
        if usesSatellite {
            contentMap.mapStyle(.hybrid(elevation: .realistic))
        } else {
            contentMap.mapStyle(.standard(elevation: .realistic))
        }
    }

    private var contentMap: some View {
        Map(position: $cameraPosition) {
            UserAnnotation()
            ForEach(posts) { post in
                if let lat = post.latitude?.value, let lon = post.longitude?.value {
                    Annotation(post.place?.name ?? "附近内容", coordinate: .init(latitude: lat, longitude: lon), anchor: .bottom) {
                        Button { selectedPost = post } label: {
                            AsyncImage(url: post.mediaAssets.first?.displayURL) { phase in
                                if let image = phase.image { image.resizable().scaledToFill() }
                                else { Color.teal.overlay { Image(systemName: "photo").foregroundStyle(.white) } }
                            }
                            .frame(width: 52, height: 52)
                            .clipShape(Circle())
                            .overlay { Circle().stroke(.white, lineWidth: 3) }
                            .overlay(alignment: .bottomLeading) {
                                if post.mediaAssets.first?.mediaType == "video" {
                                    Image(systemName: "play.fill").font(.caption).foregroundStyle(.white).padding(5)
                                }
                            }
                            .shadow(radius: 5, y: 3)
                        }
                    }
                }
            }
            ForEach(places) { place in
                if let lat = place.latitude?.value, let lon = place.longitude?.value {
                    Annotation(place.name, coordinate: .init(latitude: lat, longitude: lon)) {
                        Button {
                            selectedLocation = LocationSelection(place: place, posts: posts)
                        } label: {
                            VStack(spacing: 3) {
                                Image(systemName: "mappin.circle.fill")
                                    .font(.title).foregroundStyle(.orange, .white)
                                Text(place.name).font(.caption2.bold())
                                    .padding(.horizontal, 6).padding(.vertical, 3)
                                    .background(.ultraThinMaterial, in: Capsule())
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .ignoresSafeArea(edges: .bottom)
    }

    private var nearbyPanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(searchText.isEmpty ? "附近的人正在这里" : "地点搜索结果")
                        .font(.headline)
                    Text("照片和视频会直接落在真实地点与拍摄时间上")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                if isLoading { ProgressView() }
            }
            HStack(spacing: 8) {
                Menu {
                    Button("1 公里") { radiusKm = 1 }
                    Button("10 公里") { radiusKm = 10 }
                    Button("同城 50 公里") { radiusKm = 50 }
                    Button("旅行发现 500 公里") { radiusKm = 500 }
                } label: {
                    Label(radiusTitle, systemImage: "location.circle.fill")
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Color.teal.opacity(0.18), in: Capsule())
                }
                mapFilter("此刻", value: "moment")
                mapFilter("今天", value: "today")
                mapFilter("全部", value: "all")
            }
            .font(.caption.bold())

            if let errorMessage {
                Text(errorMessage).font(.caption).foregroundStyle(.red)
            } else if posts.isEmpty && !isLoading {
                Text("附近暂时没有公开内容").foregroundStyle(.secondary)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(posts.prefix(12)) { post in
                            Button {
                                selectedPost = post
                                focus(on: post)
                            } label: {
                                HStack(spacing: 9) {
                                    AsyncImage(url: post.mediaAssets.first?.displayURL) { phase in
                                        if let image = phase.image { image.resizable().scaledToFill() } else { Color.gray.opacity(0.2) }
                                    }
                                    .frame(width: 50, height: 50).clipShape(Circle())
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(post.place?.name ?? "附近").font(.subheadline.bold()).lineLimit(1)
                                        Text(post.memoryTimeText).font(.caption2).foregroundStyle(.secondary)
                                        if let distance = post.distanceMeters {
                                            Text(distance < 1000 ? "\(distance)米" : String(format: "%.1f公里", Double(distance) / 1000))
                                                .font(.caption2).foregroundStyle(.teal)
                                        }
                                    }
                                }
                                .padding(8)
                                .background(Color.white.opacity(0.74), in: RoundedRectangle(cornerRadius: 14))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
        .padding(14)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .padding(12)
    }

    @MainActor
    private func loadNearby(latitude: Double, longitude: Double) async {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            let nearby = try await APIClient.shared.nearbyPosts(
                latitude: latitude,
                longitude: longitude,
                radiusKm: radiusKm,
                timeRange: timeRange,
                token: session.accessToken
            )
            posts = nearby
            fitPosts()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    @MainActor
    private func reloadNearby() async {
        let coordinate = locationManager.location?.coordinate
            ?? CLLocationCoordinate2D(latitude: 31.2304, longitude: 121.4737)
        await loadNearby(latitude: coordinate.latitude, longitude: coordinate.longitude)
    }

    private var radiusTitle: String {
        if radiusKm < 2 { return "1km" }
        if radiusKm < 20 { return "10km" }
        if radiusKm < 100 { return "同城" }
        return "旅行"
    }

    private func mapFilter(_ title: String, value: String) -> some View {
        Button(title) { timeRange = value }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(timeRange == value ? Color.teal.opacity(0.28) : Color.white.opacity(0.18), in: Capsule())
    }

    private func fitPosts() {
        let coordinates = posts.compactMap { post -> CLLocationCoordinate2D? in
            guard let lat = post.latitude?.value, let lon = post.longitude?.value else { return nil }
            return .init(latitude: lat, longitude: lon)
        }
        guard !coordinates.isEmpty else { return }
        let lats = coordinates.map(\.latitude), lons = coordinates.map(\.longitude)
        let fittedSpan = MKCoordinateSpan(
            latitudeDelta: max(0.3, ((lats.max() ?? 0) - (lats.min() ?? 0)) * 1.62),
            longitudeDelta: max(0.3, ((lons.max() ?? 0) - (lons.min() ?? 0)) * 1.45)
        )
        cameraPosition = .region(.init(
            center: .init(
                latitude: ((lats.min() ?? 0) + (lats.max() ?? 0)) / 2 - fittedSpan.latitudeDelta * 0.16,
                longitude: ((lons.min() ?? 0) + (lons.max() ?? 0)) / 2
            ),
            span: fittedSpan
        ))
    }

    private func focus(on post: PostSummary) {
        guard let lat = post.latitude?.value, let lon = post.longitude?.value else { return }
        cameraPosition = .region(.init(center: .init(latitude: lat, longitude: lon), span: .init(latitudeDelta: 0.12, longitudeDelta: 0.12)))
    }

    private func focus(on place: Place) {
        guard let lat = place.latitude?.value, let lon = place.longitude?.value else { return }
        cameraPosition = .region(.init(center: .init(latitude: lat, longitude: lon), span: .init(latitudeDelta: 0.08, longitudeDelta: 0.08)))
    }
}
