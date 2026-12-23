import ConnectionDemo
import LocalConnection
import SwiftUI

@main
struct AppEntry: App {
    @State private var model = PlayerDemoModel(client: HubClient(playerID: .persistent()))

    var body: some Scene {
        WindowGroup {
            ContentView(model: model)
        }
    }
}
