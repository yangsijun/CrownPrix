import SwiftUI

@main
struct CrownPrix_Watch_AppApp: App {
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            ContentView()
                .onAppear {
                    PersistenceManager.migrateForLeaderboardGeneration()
                    PersistenceManager.migrateForTrackGeometry()
                    PersistenceManager.cleanupInvalidRecords()
                    WatchConnectivityManager.shared.activate()
                    ProStore.shared.start()
                }
        }
        .onChange(of: scenePhase) {
            if scenePhase == .active {
                WatchConnectivityManager.shared.requestAuthStatus()
                Task { await ProStore.shared.refresh() }
            }
        }
    }
}
