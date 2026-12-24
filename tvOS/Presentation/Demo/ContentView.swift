import ConnectionDemo
import LocalConnection
import SwiftUI

struct ContentView: View {
    @State private var model = HostDemoModel(host: HubHost())

    @FocusState private var isStartFocused: Bool

    var body: some View {
        HStack(alignment: .top, spacing: 80) {
            VStack(spacing: 50) {
                content
                startButton
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            sidebar
                .frame(width: 480, alignment: .leading)
        }
        .padding(60)
        .onChange(of: canStart) { _, canStart in
            // A button that has just been enabled does not get focus by itself.
            isStartFocused = canStart
        }
        .task {
            // The screen saver would interrupt the game, since nobody touches the remote.
            UIApplication.shared.isIdleTimerDisabled = true
            await model.start(name: UIDevice.current.name)
        }
        .onDisappear {
            UIApplication.shared.isIdleTimerDisabled = false
            Task { await model.stop() }
        }
    }

    @ViewBuilder private var content: some View {
        switch model.phase {
        case .lobby:
            Text("Open GameHub on your phone")
                .font(.title2)
            if let room = model.room {
                Text("Choose “\(room.name)” and enter the code:")
                    .foregroundStyle(.secondary)
                Text(verbatim: room.code)
                    .font(.system(size: 180, weight: .bold, design: .rounded))
                    .kerning(20)
            }
        case let .question(question):
            Text(question.text)
                .font(.title)
                .multilineTextAlignment(.center)
            ForEach(question.options, id: \.self) { option in
                Text(option)
                    .font(.title3)
            }
            Text("Answers: \(model.answeredCount) of \(model.connectedCount)")
                .foregroundStyle(.secondary)
        case let .result(result):
            Text(result.question.text)
                .font(.title)
                .multilineTextAlignment(.center)
            ForEach(result.question.options.indices, id: \.self) { index in
                HStack {
                    Text(result.question.options[index])
                    Spacer()
                    Text(result.counts[index], format: .number)
                        .monospacedDigit()
                }
                .font(.title3)
                .frame(width: 700)
            }
        }
    }

    @ViewBuilder private var startButton: some View {
        if !isAsking {
            Button(model.phase == .lobby ? "Start" : "Next question") {
                Task { await model.startRound() }
            }
            .focused($isStartFocused)
            .disabled(!canStart)
        }
    }

    private var isAsking: Bool {
        if case .question = model.phase { true } else { false }
    }

    private var canStart: Bool {
        !isAsking && model.connectedCount > 0
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 24) {
            if model.phase != .lobby, let room = model.room {
                Text("Code: \(room.code)")
                    .font(.headline)
            }
            Text("Players")
                .font(.headline)
            if model.players.isEmpty {
                Text("Waiting for phones…")
                    .foregroundStyle(.secondary)
            }
            ForEach(model.players) { player in
                Label(player.name, systemImage: icon(for: player))
                    .lineLimit(1)
                    .opacity(player.isConnected ? 1 : 0.4)
            }
            if let problem = model.problem {
                Label(problem, systemImage: "exclamationmark.triangle")
                    .foregroundStyle(.orange)
            }
        }
    }

    private func icon(for player: Player) -> String {
        if !player.isConnected {
            "wifi.slash"
        } else if model.hasAnswered(player) {
            "checkmark.circle.fill"
        } else {
            "iphone"
        }
    }
}
