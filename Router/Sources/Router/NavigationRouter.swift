import Combine
import DependencyInjection

@MainActor
public final class NavigationRouter<Route: Hashable>: NavigationRouting {
    @Published public var path: [Route] = []

    public init() {}

    public static func register(in container: ContainerInterface) -> NavigationRouter<Route> {
        if let router = container.resolve(NavigationRouter<Route>.self) {
            return router
        }
        let router = NavigationRouter<Route>()
        container.register(NavigationRouter<Route>.self, instance: router)
        return router
    }

    public func push(route: Route) {
        path.append(route)
    }

    public func pop() {
        guard !path.isEmpty else { return }
        path.removeLast()
    }

    public func popAll() {
        path.removeAll()
    }
}
