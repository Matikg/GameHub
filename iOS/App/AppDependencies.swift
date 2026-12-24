import DependencyInjection
import Router

@MainActor
enum AppDependencies {
    static func register() {
        let container = ContainerManager.shared.container(for: .main)
        _ = MobileRouter.register(in: container)
    }
}
