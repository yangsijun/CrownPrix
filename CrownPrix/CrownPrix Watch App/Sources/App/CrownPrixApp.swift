import SwiftUI

@main
struct CrownPrix_Watch_AppApp: App {
    @Environment(\.scenePhase) private var scenePhase

    #if SCREENSHOTS
    init() { ScreenshotMode.seed() }
    #endif

    var body: some Scene {
        WindowGroup {
            #if SCREENSHOTS
            if ScreenshotMode.screenName.hasPrefix("garage") {
                NavigationStack { GarageView() }
            } else {
                ContentView()
            }
            #else
            ContentView()
                .onAppear {
                    PersistenceManager.migrateForLeaderboardGeneration()
                    PersistenceManager.migrateForTrackGeometry()
                    PersistenceManager.cleanupInvalidRecords()
                    WatchConnectivityManager.shared.activate()
                    ProStore.shared.start()
                }
            #endif
        }
        .onChange(of: scenePhase) {
            if scenePhase == .active {
                WatchConnectivityManager.shared.requestAuthStatus()
                Task { await ProStore.shared.refresh() }
            }
        }
    }
}
