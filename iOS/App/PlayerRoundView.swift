import ConnectionDemo
import LocalConnection
import SwiftUI

struct PlayerRoundView: View {
    let model: PlayerDemoModel
    let hub: DiscoveredHub
    let isReconnecting: Bool

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                if isReconnecting {
                    Label("Connection lost, reconnecting…", systemImage: "wifi.exclamationmark")
                        .foregroundStyle(.orange)
                }
                content
            }
            .frame(maxWidth: 500)
            .padding()
            .frame(maxWidth: .infinity)
        }
        .navigationTitle(hub.name)
        .toolbar {
            Button("Leave") {
                Task { await model.leave() }
            }
        }
    }

    @ViewBuilder private var content: some View {
        switch model.phase {
        case .lobby:
            if !isReconnecting {
                ContentUnavailableView(
                    "You're in!",
                    systemImage: "checkmark.circle",
                    description: Text("Start the round on the Apple TV.")
                )
            }
        case let .question(question):
            Text(question.text)
                .font(.title.bold())
                .multilineTextAlignment(.center)
            ForEach(question.options.indices, id: \.self) { index in
                Button {
                    Task { await model.choose(index) }
                } label: {
                    Label(question.options[index], systemImage: model.answer == index ? "checkmark.circle.fill" : "circle")
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(8)
                }
                .buttonStyle(.bordered)
                .disabled(model.answer != nil || isReconnecting)
            }
            if model.answer != nil {
                Text("Answer sent. Waiting for the others…")
                    .foregroundStyle(.secondary)
            }
        case let .result(result):
            Text(result.question.text)
                .font(.title.bold())
                .multilineTextAlignment(.center)
            ForEach(result.question.options.indices, id: \.self) { index in
                HStack {
                    Text(result.question.options[index])
                        .fontWeight(model.answer == index ? .bold : .regular)
                    Spacer()
                    Text(result.counts[index], format: .number)
                        .monospacedDigit()
                }
                .font(.title3)
                .accessibilityElement(children: .combine)
            }
        }
    }
}
