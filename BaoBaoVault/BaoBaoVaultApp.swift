import SwiftUI

@main
struct BaoBaoVaultApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var lock = LockManager()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(lock)
                .onChange(of: scenePhase) { _, phase in
                    if phase != .active { lock.lockNow() }
                }
        }
    }
}
