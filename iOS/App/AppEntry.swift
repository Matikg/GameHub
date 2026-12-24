import SwiftUI

@main
struct AppEntry: App {
    private let rootViewModel: RootViewModel

    init() {
        AppDependencies.register()
        rootViewModel = RootViewModel()
    }

    var body: some Scene {
        WindowGroup {
            RootView(viewModel: rootViewModel)
        }
    }
}
