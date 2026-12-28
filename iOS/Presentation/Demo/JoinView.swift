import ConnectionDemo
import LocalConnection
import SwiftUI

struct JoinView: View {
    let model: PlayerDemoModel

    @AppStorage("playerName") private var name = ""
    @State private var selectedHubID: DiscoveredHub.ID?
    @State private var code = ""
    @FocusState private var isEnteringCode: Bool

    var body: some View {
        Form {
            Section("Your name") {
                TextField("Name", text: $name)
                    .textContentType(.givenName)
            }

            Section("Apple TV") {
                ForEach(model.hubs) { hub in
                    Button {
                        selectedHubID = hub.id
                    } label: {
                        HStack {
                            Label(hub.name, systemImage: "appletv")
                            Spacer()
                            if hub.id == selectedHub?.id {
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                    .accessibilityAddTraits(hub.id == selectedHub?.id ? .isSelected : [])
                }
                if model.hubs.isEmpty {
                    searchStatus
                }
            }

            Section {
                TextField("4-digit code", text: $code)
                    .keyboardType(.numberPad)
                    .focused($isEnteringCode)
                    .font(.title2.monospacedDigit())
                    .onChange(of: code) { _, new in
                        code = Room.code(fromInput: new)
                        // The number pad has no key that closes it and covers the Join button.
                        if code.count == 4 {
                            isEnteringCode = false
                        }
                    }
            } header: {
                Text("Code from the TV")
            } footer: {
                if let failure = model.failure {
                    Text(failure.message)
                        .foregroundStyle(.red)
                }
            }

            Button(action: join) {
                HStack {
                    Text(isJoining ? "Joining…" : "Join")
                    if isJoining {
                        Spacer()
                        ProgressView()
                    }
                }
            }
            .disabled(!canJoin)
        }
        .navigationTitle("GameHub")
    }

    @ViewBuilder private var searchStatus: some View {
        switch model.searchIssue {
        case .localNetworkDenied:
            Text("GameHub needs access to the local network to find the Apple TV.")
            if let url = URL(string: UIApplication.openSettingsURLString) {
                Link("Open Settings", destination: url)
            }
        case let .other(message):
            Text(message)
        case nil:
            HStack {
                Text("Searching… Open GameHub on the Apple TV and keep Wi-Fi on.")
                    .foregroundStyle(.secondary)
                Spacer()
                ProgressView()
            }
        }
    }

    /// A single Apple TV does not have to be chosen by hand.
    private var selectedHub: DiscoveredHub? {
        model.hubs.first { $0.id == selectedHubID } ?? (model.hubs.count == 1 ? model.hubs.first : nil)
    }

    private var trimmedName: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var isJoining: Bool {
        if case .joining = model.state { true } else { false }
    }

    private var canJoin: Bool {
        !isJoining && selectedHub != nil && code.count == 4 && !trimmedName.isEmpty
    }

    private func join() {
        guard let hub = selectedHub else { return }
        Task { await model.join(hub, code: code, name: trimmedName) }
    }
}

private extension JoinFailure {
    var message: LocalizedStringKey {
        switch self {
        case .unreachable: "Could not reach the Apple TV. Try again."
        case .rejected(.wrongCode): "Wrong code. Check the TV screen."
        case .rejected(.tooManyAttempts): "Too many wrong codes. Wait a moment and try again."
        case .rejected(.roomFull): "The room is full."
        case .rejected(.incompatibleVersion): "Update GameHub on this phone and on the Apple TV."
        case .rejected(.removed): "You were removed from the room."
        case .rejected(.roomClosed): "The room was closed. Enter the new code from the TV."
        case .rejected(.replaced): "Another device joined as the same player."
        }
    }
}
