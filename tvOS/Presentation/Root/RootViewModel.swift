import DependencyInjection
import Router

@MainActor
final class RootViewModel {
    @Injected private(set) var navigationRouter: TVRouter

    func createRoom() {
        navigationRouter.push(route: .createRoom)
    }
}
