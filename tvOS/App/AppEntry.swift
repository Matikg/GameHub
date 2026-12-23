import ConnectionDemo
import LocalConnection
import SwiftUI

@main
struct AppEntry: App {
    @State private var model = HostDemoModel(host: HubHost())

    var body: some Scene {
        WindowGroup {
            ContentView(model: model)
        }
    }
}
