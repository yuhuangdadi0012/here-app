import SwiftUI

@main
struct HereApp: App {
    @StateObject private var session = AppSession()
    @StateObject private var events = AppEventCenter.shared

    var body: some Scene {
        WindowGroup {
            Group {
                if session.isAuthenticated {
                    RootView()
                } else {
                    AuthView()
                }
            }
            .environmentObject(session)
            .environmentObject(events)
        }
    }
}
