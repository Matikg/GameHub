import DependencyInjection
import Testing

@MainActor
struct DependencyInjectionTests {
    private final class Service {}

    @Test func injectedResolvesRegisteredInstance() {
        let manager = ContainerManager.shared
        let scope = Scope.custom("injection-test")
        defer { manager.removeContainer(for: scope) }

        let service = Service()
        manager.container(for: scope).register(Service.self, instance: service)
        @Injected(scope: scope) var injected: Service
        #expect(injected === service)
    }
}
