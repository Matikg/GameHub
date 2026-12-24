import Combine

@MainActor
public protocol NavigationRouting: ObservableObject {
    associatedtype Route: Hashable

    var path: [Route] { get set }

    func push(route: Route)
    func pop()
    func popAll()
}
