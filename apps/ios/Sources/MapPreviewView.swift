import CoreLocation
import MapKit
import SwiftUI

struct MapPreviewView: View {
    @StateObject private var locationManager = LocationManager()
    @State private var cameraPosition: MapCameraPosition = .region(
        MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: 39.9042, longitude: 116.4074),
            span: MKCoordinateSpan(latitudeDelta: 0.12, longitudeDelta: 0.12)
        )
    )
    @State private var places: [Place] = []
    @State private var searchText = ""
    @State private var isLoading = false
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            ZStack(alignment: .bottom) {
                Map(position: $cameraPosition) {
                    UserAnnotation()
                    ForEach(mappablePlaces) { place in
                        Annotation(place.name, coordinate: coordinate(for: place)) {
                            Image(systemName: "mappin.circle.fill")
                                .font(.title)
                                .foregroundStyle(.white, Color(red: 0.05, green: 0.45, blue: 0.43))
                                .shadow(radius: 4, y: 2)
                        }
                    }
                }
                .mapStyle(.standard(elevation: .realistic))
                .ignoresSafeArea(edges: .bottom)

                placePanel
            }
            .navigationTitle("此刻，你在这里")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $searchText, prompt: "搜索城市、地标或餐厅")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("定位", systemImage: "location.fill") {
                        locationManager.requestLocation()
                    }
                }
            }
            .task {
                await loadNearby(latitude: 39.9042, longitude: 116.4074)
            }
            .task(id: searchText) {
                guard !searchText.isEmpty else { return }
                try? await Task.sleep(for: .milliseconds(350))
                guard !Task.isCancelled else { return }
                await search()
            }
            .onChange(of: locationManager.location) { _, location in
                guard let coordinate = location?.coordinate else { return }
                cameraPosition = .region(
                    MKCoordinateRegion(
                        center: coordinate,
                        span: MKCoordinateSpan(latitudeDelta: 0.08, longitudeDelta: 0.08)
                    )
                )
                Task { await loadNearby(latitude: coordinate.latitude, longitude: coordinate.longitude) }
            }
        }
    }

    private var placePanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(searchText.isEmpty ? "附近的地点" : "搜索结果")
                        .font(.title3.bold())
                    Text("把回忆留在真实地点，而不是消失在相册里。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if isLoading { ProgressView() }
            }

            if let errorMessage {
                ContentUnavailableView(
                    "暂时连不上 Here",
                    systemImage: "wifi.exclamationmark",
                    description: Text(errorMessage)
                )
            } else if places.isEmpty && !isLoading {
                ContentUnavailableView.search(text: searchText)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(spacing: 10) {
                        ForEach(places) { place in
                            Button {
                                focus(on: place)
                            } label: {
                                PlaceCard(place: place)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .frame(height: 92)
            }
        }
        .padding(16)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        .padding(12)
    }

    private var mappablePlaces: [Place] {
        places.filter { $0.latitude != nil && $0.longitude != nil }
    }

    private func coordinate(for place: Place) -> CLLocationCoordinate2D {
        CLLocationCoordinate2D(
            latitude: place.latitude?.value ?? 0,
            longitude: place.longitude?.value ?? 0
        )
    }

    private func focus(on place: Place) {
        guard place.latitude != nil, place.longitude != nil else { return }
        cameraPosition = .region(
            MKCoordinateRegion(
                center: coordinate(for: place),
                span: MKCoordinateSpan(latitudeDelta: 0.025, longitudeDelta: 0.025)
            )
        )
    }

    @MainActor
    private func loadNearby(latitude: Double, longitude: Double) async {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        do {
            places = try await APIClient.shared.nearbyPlaces(latitude: latitude, longitude: longitude)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    @MainActor
    private func search() async {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        do {
            places = try await APIClient.shared.searchPlaces(query: searchText)
            if let first = mappablePlaces.first { focus(on: first) }
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

private struct PlaceCard: View {
    let place: Place

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(place.name)
                .font(.headline)
                .foregroundStyle(.primary)
                .lineLimit(1)
            Text(place.subtitle.isEmpty ? "中国" : place.subtitle)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(2)
        }
        .padding(12)
        .frame(width: 190, height: 82, alignment: .leading)
        .background(Color.white.opacity(0.72), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}
