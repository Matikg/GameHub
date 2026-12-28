import Router
import SwiftUI

struct RootView: View {
    private let viewModel: RootViewModel
    @ObservedObject private var router: MobileRouter

    init(viewModel: RootViewModel) {
        self.viewModel = viewModel
        router = viewModel.navigationRouter
    }

    var body: some View {
        NavigationStack(path: $router.path) {
            VStack(spacing: 32) {
                Text("GameHub")
                    .font(.largeTitle.bold())
                Button("Join a game", action: viewModel.joinGame)
                    .buttonStyle(.borderedProminent)
            }
            .navigationDestination(for: MobileRoute.self) { route in
                route
            }
        }
    }
}
