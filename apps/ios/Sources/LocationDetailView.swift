import MapKit
import SwiftUI

struct LocationSelection: Identifiable {
    let id: String
    let name: String
    let subtitle: String
    let coordinate: CLLocationCoordinate2D
    let posts: [PostSummary]

    init?(post: PostSummary, relatedPosts: [PostSummary] = []) {
        guard let place = post.place,
              let latitude = post.latitude?.value,
              let longitude = post.longitude?.value else { return nil }
        id = place.id.uuidString
        name = place.name
        subtitle = [place.province, place.city, place.district]
            .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
        coordinate = .init(latitude: latitude, longitude: longitude)
        let matches = relatedPosts.filter { $0.place?.id == place.id }
        posts = matches.isEmpty ? [post] : matches
    }

    init?(place: Place, posts: [PostSummary]) {
        guard let latitude = place.latitude?.value,
              let longitude = place.longitude?.value else { return nil }
        id = place.id.uuidString
        name = place.name
        subtitle = place.subtitle
        coordinate = .init(latitude: latitude, longitude: longitude)
        self.posts = posts.filter { $0.place?.id == place.id }
    }
}

struct LocationDetailView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var session: AppSession
    let location: LocationSelection
    @State private var selectedPost: PostSummary?
    @State private var position: MapCameraPosition

    init(location: LocationSelection) {
        self.location = location
        _position = State(initialValue: .region(.init(
            center: location.coordinate,
            span: .init(latitudeDelta: 0.08, longitudeDelta: 0.08)
        )))
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Map(position: $position) {
                    Marker(location.name, coordinate: location.coordinate).tint(.teal)
                }
                .mapStyle(.standard(elevation: .realistic))
                .frame(height: 300)
                .overlay(alignment: .bottomTrailing) {
                    Button {
                        position = .region(.init(center: location.coordinate, span: .init(latitudeDelta: 0.035, longitudeDelta: 0.035)))
                    } label: {
                        Image(systemName: "scope").font(.title3).padding(12).background(.ultraThinMaterial, in: Circle())
                    }
                    .padding()
                }

                VStack(alignment: .leading, spacing: 10) {
                    Label(location.name, systemImage: "mappin.and.ellipse")
                        .font(.title2.bold())
                    if !location.subtitle.isEmpty {
                        Text(location.subtitle).font(.subheadline).foregroundStyle(.secondary)
                    }
                    Text("\(location.posts.count) 条此刻与回忆")
                        .font(.caption.bold()).foregroundStyle(.teal)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(18)

                if location.posts.isEmpty {
                    ContentUnavailableView("这里还没有公开内容", systemImage: "photo.on.rectangle.angled")
                } else {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 12) {
                            ForEach(location.posts) { post in
                                Button { selectedPost = post } label: {
                                    VStack(alignment: .leading, spacing: 6) {
                                        AsyncImage(url: post.mediaAssets.first?.displayURL) { phase in
                                            if let image = phase.image { image.resizable().scaledToFill() }
                                            else { Color.gray.opacity(0.2) }
                                        }
                                        .frame(width: 132, height: 168).clipped()
                                        .clipShape(RoundedRectangle(cornerRadius: 14))
                                        Text(post.memoryKindLabel + " · " + post.memoryTimeText)
                                            .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                                    }
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 18)
                    }
                }
                Spacer(minLength: 12)
            }
            .navigationTitle("地点")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("完成") { dismiss() } } }
            .fullScreenCover(item: $selectedPost) { PostDetailView(post: $0).environmentObject(session) }
        }
    }
}
