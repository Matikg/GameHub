import DependencyInjection
import Router
import Testing

private enum Route: Hashable {
    case first, second
}

@MainActor
@Test func stackOperations() {
    let router = NavigationRouter<Route>()
    router.push(route: .first)
    router.push(route: .second)
    router.pop()
    #expect(router.path == [.first])
    router.popAll()
    router.pop()
    #expect(router.path.isEmpty)
}

@MainActor
@Test func registrationReusesRouterWithinContainer() {
    let container = Container()
    let router = NavigationRouter<Route>.register(in: container)
    #expect(NavigationRouter<Route>.register(in: container) === router)
    #expect(NavigationRouter<Route>.register(in: Container()) !== router)
}
