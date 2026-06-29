import CoreLocation
import MapKit
import SwiftUI
import UIKit

struct MapPreviewView: View {
    @EnvironmentObject private var session: AppSession
    @EnvironmentObject private var events: AppEventCenter
    @StateObject private var locationManager = LocationManager()
    @State private var cameraPosition: MapCameraPosition = .region(
        MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: 31.2304, longitude: 121.4737),
            span: MKCoordinateSpan(latitudeDelta: 8, longitudeDelta: 8)
        )
    )
    @State private var posts: [PostSummary] = []
    @State private var clusters: [MapClusterSummary] = []
    @State private var places: [Place] = []
    @State private var searchText = ""
    @State private var selectedPost: PostSummary?
    @State private var selectedLocation: LocationSelection?
    @State private var isLoading = false
    @State private var usesSatellite = false
    @State private var radiusKm = 10.0
    @State private var timeRange = "all"
    @State private var sort = "hot"
    @State private var errorMessage: String?
    @State private var visibleRegion = MKCoordinateRegion(
        center: CLLocationCoordinate2D(latitude: 31.2304, longitude: 121.4737),
        span: MKCoordinateSpan(latitudeDelta: 8, longitudeDelta: 8)
    )
    @State private var clusterLoadTask: Task<Void, Never>?

    var body: some View {
        NavigationStack {
            ZStack(alignment: .bottom) {
                styledMap
                VStack {
                    mapStatusCard
                    Text(locationManager.authorizationStatus == .denied || locationManager.authorizationStatus == .restricted ? "定位兜底模式" : "定位可用模式")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(.ultraThinMaterial, in: Capsule())
                        .accessibilityIdentifier(locationManager.authorizationStatus == .denied || locationManager.authorizationStatus == .restricted ? "map.status.denied" : "map.status.allowed")
                    Spacer()
                }
                .padding(.top, 8)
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
                locationManager.requestLocation()
                await loadNearby(latitude: 31.2304, longitude: 121.4737)
                await loadMapClusters()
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
                Task {
                    await loadNearby(latitude: coordinate.latitude, longitude: coordinate.longitude)
                    await loadMapClusters()
                }
            }
            .onChange(of: radiusKm) { _, _ in Task { await reloadNearby(); await loadMapClusters() } }
            .onChange(of: timeRange) { _, _ in Task { await reloadNearby(); await loadMapClusters() } }
            .onChange(of: sort) { _, _ in Task { await reloadNearby(); await loadMapClusters() } }
            .onChange(of: events.contentRevision) { _, _ in Task { await reloadNearby(); await loadMapClusters() } }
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
            ForEach(clusters) { cluster in
                Annotation(cluster.title, coordinate: cluster.coordinate, anchor: .bottom) {
                    Button {
                        if let post = cluster.previewPost, cluster.count == 1 {
                            selectedPost = post
                        } else {
                            focus(on: cluster)
                        }
                    } label: {
                        if let post = cluster.previewPost, cluster.count == 1 {
                            postMarker(post)
                        } else {
                            clusterMarker(cluster)
                        }
                    }
                    .buttonStyle(.plain)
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
        .onMapCameraChange(frequency: .onEnd) { context in
            visibleRegion = context.region
            scheduleClusterLoad()
        }
    }

    private var mapStatusCard: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: locationManager.authorizationStatus == .denied ? "location.slash" : "location.fill")
                .foregroundStyle(.teal)
                .frame(width: 28, height: 28)
                .background(.white.opacity(0.72), in: Circle())
            VStack(alignment: .leading, spacing: 3) {
                Text(locationManager.locationName)
                    .font(.subheadline.bold())
                Text(locationStatusText)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
            Spacer()
            if locationManager.authorizationStatus == .denied || locationManager.authorizationStatus == .restricted {
                Button("设置") {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        UIApplication.shared.open(url)
                    }
                }
                .font(.caption.bold())
                .buttonStyle(.bordered)
            }
        }
        .padding(12)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .padding(.horizontal, 12)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(locationManager.locationName) \(locationStatusText)")
    }

    private var locationStatusText: String {
        if let message = locationManager.locationErrorMessage { return message }
        if locationManager.authorizationStatus == .notDetermined {
            return "允许定位后会展示附近公开内容；Here 不会默认公开你的精准位置。"
        }
        if locationManager.location == nil {
            return "正在定位，也可以直接搜索城市、学校、商场或景点。"
        }
        return "正在按你选择的距离展示附近公开照片和视频。"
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
                    Button("100 米") { radiusKm = 0.1 }
                    Button("500 米") { radiusKm = 0.5 }
                    Button("1 公里") { radiusKm = 1 }
                    Button("5 公里") { radiusKm = 5 }
                    Button("10 公里") { radiusKm = 10 }
                } label: {
                    Label(radiusTitle, systemImage: "location.circle.fill")
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Color.teal.opacity(0.18), in: Capsule())
                }
                mapFilter("今天", value: "today")
                mapFilter("本周", value: "week")
                mapFilter("本月", value: "month")
                mapFilter("全部历史", value: "all")
                Menu {
                    Button("最新") { sort = "latest" }
                    Button("热门") { sort = "hot" }
                    Button("历史") { sort = "history" }
                } label: {
                    Label(sortTitle, systemImage: "arrow.up.arrow.down")
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Color.white.opacity(0.18), in: Capsule())
                }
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
        .accessibilityIdentifier("map.nearby.panel")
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
                sort: sort,
                token: session.accessToken
            )
            posts = nearby
            fitPosts()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    @MainActor
    private func loadMapClusters() async {
        do {
            clusters = try await APIClient.shared.mapClusters(
                north: visibleRegion.center.latitude + visibleRegion.span.latitudeDelta / 2,
                south: visibleRegion.center.latitude - visibleRegion.span.latitudeDelta / 2,
                east: visibleRegion.center.longitude + visibleRegion.span.longitudeDelta / 2,
                west: visibleRegion.center.longitude - visibleRegion.span.longitudeDelta / 2,
                zoom: estimatedZoom,
                timeRange: timeRange,
                sort: sort,
                token: session.accessToken
            )
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    @MainActor
    private func scheduleClusterLoad() {
        clusterLoadTask?.cancel()
        clusterLoadTask = Task {
            try? await Task.sleep(for: .milliseconds(350))
            guard !Task.isCancelled else { return }
            await loadMapClusters()
        }
    }

    @MainActor
    private func reloadNearby() async {
        let coordinate = locationManager.location?.coordinate
            ?? CLLocationCoordinate2D(latitude: 31.2304, longitude: 121.4737)
        await loadNearby(latitude: coordinate.latitude, longitude: coordinate.longitude)
    }

    private var radiusTitle: String {
        if radiusKm < 0.2 { return "100m" }
        if radiusKm < 0.8 { return "500m" }
        if radiusKm < 2 { return "1km" }
        if radiusKm < 8 { return "5km" }
        return "10km"
    }

    private var sortTitle: String {
        switch sort {
        case "latest": return "最新"
        case "history": return "历史"
        default: return "热门"
        }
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

    private var localMapClusters: [MapPostCluster] {
        let longitudeCell = max(0.002, visibleRegion.span.longitudeDelta / 7)
        let latitudeCell = max(0.002, visibleRegion.span.latitudeDelta / 10)
        let grouped = Dictionary(grouping: posts.compactMap { post -> PostSummary? in
            post.feedCoordinate == nil ? nil : post
        }) { post in
            let coordinate = post.feedCoordinate ?? .init(latitude: 0, longitude: 0)
            let column = Int(floor(coordinate.longitude / longitudeCell))
            let row = Int(floor(coordinate.latitude / latitudeCell))
            return "\(row):\(column)"
        }
        return grouped.map { key, posts in MapPostCluster(id: key, posts: posts) }
    }

    private func focus(on cluster: MapClusterSummary) {
        cameraPosition = .region(.init(
            center: cluster.coordinate,
            span: .init(
                latitudeDelta: max(0.02, visibleRegion.span.latitudeDelta / 2.6),
                longitudeDelta: max(0.02, visibleRegion.span.longitudeDelta / 2.6)
            )
        ))
    }

    private var estimatedZoom: Double {
        max(1, min(20, log2(360 / max(0.001, visibleRegion.span.longitudeDelta))))
    }

    private func postMarker(_ post: PostSummary) -> some View {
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

    private func clusterMarker(_ cluster: MapClusterSummary) -> some View {
        VStack(spacing: 3) {
            ZStack {
                Circle().fill(.teal.gradient)
                Text("\(cluster.count)")
                    .font(.headline.bold())
                    .foregroundStyle(.white)
            }
            .frame(width: 56, height: 56)
            .overlay { Circle().stroke(.white, lineWidth: 3) }
            Text(cluster.title)
                .font(.caption2.bold())
                .lineLimit(1)
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .background(.ultraThinMaterial, in: Capsule())
        }
        .shadow(radius: 5, y: 3)
    }
}

private extension MapClusterSummary {
    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude.value, longitude: longitude.value)
    }

    var title: String {
        dominantPlace?.name ?? "\(count) 个内容"
    }
}

private struct MapPostCluster: Identifiable {
    let id: String
    let posts: [PostSummary]

    var coordinate: CLLocationCoordinate2D {
        let coordinates = posts.compactMap(\.feedCoordinate)
        guard !coordinates.isEmpty else { return .init(latitude: 0, longitude: 0) }
        return .init(
            latitude: coordinates.map(\.latitude).reduce(0, +) / Double(coordinates.count),
            longitude: coordinates.map(\.longitude).reduce(0, +) / Double(coordinates.count)
        )
    }

    var title: String {
        posts.first?.place?.name ?? "\(posts.count) 个内容"
    }
}
