import DependencyInjection
import Router

@MainActor
final class RootViewModel {
    @Injected private(set) var navigationRouter: MobileRouter

    func joinGame() {
        navigationRouter.push(route: .joinGame)
    }
}
