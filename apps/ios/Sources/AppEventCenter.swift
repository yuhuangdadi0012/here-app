import Foundation

@MainActor
final class AppEventCenter: ObservableObject {
    static let shared = AppEventCenter()

    @Published private(set) var contentRevision = 0
    @Published var hasUnsavedPublishDraft = false
    @Published private(set) var requestedTab: String?

    private init() {}

    func notifyContentChanged() {
        contentRevision += 1
    }

    func clearPublishDraft() {
        hasUnsavedPublishDraft = false
    }

    func requestTab(_ tab: String) {
        requestedTab = tab
    }

    func clearRequestedTab() {
        requestedTab = nil
    }
}
