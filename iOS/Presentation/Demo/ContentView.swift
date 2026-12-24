import ConnectionDemo
import LocalConnection
import SwiftUI

struct ContentView: View {
    @State private var model = PlayerDemoModel(client: HubClient(playerID: .persistent()))

    var body: some View {
        ZStack {
            switch model.state {
            case .idle, .searching, .joining:
                JoinView(model: model)
            case let .connected(hub):
                PlayerRoundView(model: model, hub: hub, isReconnecting: false)
            case let .reconnecting(hub):
                PlayerRoundView(model: model, hub: hub, isReconnecting: true)
            }
        }
        .task { await model.start() }
        .onChange(of: isInRoom) { _, isInRoom in
            // A locked phone drops out of the game.
            UIApplication.shared.isIdleTimerDisabled = isInRoom
        }
        .onDisappear {
            UIApplication.shared.isIdleTimerDisabled = false
            Task { await model.stop() }
        }
    }

    private var isInRoom: Bool {
        switch model.state {
        case .connected, .reconnecting: true
        case .idle, .searching, .joining: false
        }
    }
}
