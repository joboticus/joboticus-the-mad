import SwiftUI

@main
struct EvenSplitApp: App {
    @StateObject private var store = AppStore()

    var body: some Scene {
        WindowGroup {
            GroupListView()
                .environmentObject(store)
        }
    }
}
