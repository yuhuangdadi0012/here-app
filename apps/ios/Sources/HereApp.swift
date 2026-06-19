import SwiftUI

@main
struct HereApp: App {
    @StateObject private var session = AppSession()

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
        }
    }
}
