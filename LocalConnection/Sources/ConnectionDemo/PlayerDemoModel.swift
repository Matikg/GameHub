import LocalConnection
import Observation

/// State of the demo screen on the phone.
@MainActor
@Observable
public final class PlayerDemoModel {
    public enum Phase: Hashable {
        case lobby
        case question(DemoQuestion)
        case result(DemoResult)
    }

    public private(set) var state = HubClientState.idle
    public private(set) var hubs: [DiscoveredHub] = []
    public private(set) var searchIssue: SearchIssue?
    public private(set) var failure: JoinFailure?
    public private(set) var phase = Phase.lobby
    public private(set) var answer: Int?

    @ObservationIgnored private let client: any HubConnecting
    @ObservationIgnored private var listening: Task<Void, Never>?

    public init(client: any HubConnecting) {
        self.client = client
    }

    public func start() async {
        guard listening == nil else { return }
        listening = Task { [weak self, events = client.events] in
            for await event in events {
                self?.handle(event)
            }
        }
        await client.startSearching()
    }

    public func stop() async {
        listening?.cancel()
        await client.stop()
    }

    public func join(_ hub: DiscoveredHub, code: String, name: String) async {
        failure = nil
        phase = .lobby
        answer = nil
        await client.join(hub, code: code, name: name)
    }

    public func leave() async {
        await client.leave()
    }

    public func choose(_ option: Int) async {
        guard case let .question(question) = phase, answer == nil,
              let payload = try? Payload(PlayerMessage.answer(questionID: question.id, option: option))
        else { return }
        answer = option
        // The answer stays available when it could not be sent.
        if await !client.send(payload), phase == .question(question) {
            answer = nil
        }
    }

    private func handle(_ event: HubClientEvent) {
        switch event {
        case let .stateChanged(state):
            self.state = state
        case let .hubsChanged(hubs):
            self.hubs = hubs
        case let .searchIssueChanged(issue):
            searchIssue = issue
        case let .disconnected(failure):
            self.failure = failure
        case let .received(payload):
            guard let message = try? payload.decode(HostMessage.self) else { return }
            handle(message)
        }
    }

    private func handle(_ message: HostMessage) {
        switch message {
        case .lobby:
            phase = .lobby
            answer = nil
        case let .question(question, answer):
            // The Apple TV knows best: an answer lost with the connection can be given again.
            phase = .question(question)
            self.answer = answer
        case let .result(result, answer):
            phase = .result(result)
            self.answer = answer
        }
    }
}
