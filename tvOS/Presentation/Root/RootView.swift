import Router
import SwiftUI

struct RootView: View {
    private let viewModel: RootViewModel
    @ObservedObject private var router: TVRouter

    init(viewModel: RootViewModel) {
        self.viewModel = viewModel
        router = viewModel.navigationRouter
    }

    var body: some View {
        NavigationStack(path: $router.path) {
            VStack(spacing: 32) {
                Text("GameHub")
                    .font(.largeTitle.bold())
                Button("Create a room", action: viewModel.createRoom)
                    .buttonStyle(.borderedProminent)
            }
            .navigationDestination(for: TVRoute.self) { route in
                route
            }
        }
    }
}
