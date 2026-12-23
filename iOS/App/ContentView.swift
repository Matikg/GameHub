import ConnectionDemo
import LocalConnection
import SwiftUI

struct ContentView: View {
    let model: PlayerDemoModel

    var body: some View {
        NavigationStack {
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
    }

    private var isInRoom: Bool {
        switch model.state {
        case .connected, .reconnecting: true
        case .idle, .searching, .joining: false
        }
    }
}
