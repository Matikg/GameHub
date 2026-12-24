import LocalConnection
import Observation

/// State of the demo screen on the Apple TV.
@MainActor
@Observable
public final class HostDemoModel {
    public enum Phase: Hashable {
        case lobby
        case question(DemoQuestion)
        case result(DemoResult)
    }

    public private(set) var room: Room?
    public private(set) var players: [Player] = []
    public private(set) var phase = Phase.lobby
    public private(set) var problem: String?

    @ObservationIgnored private let host: any HubHosting
    @ObservationIgnored private var listening: Task<Void, Never>?
    private var round: DemoRound?
    private var roundNumber = 0

    public init(host: any HubHosting) {
        self.host = host
    }

    public var connectedCount: Int {
        players.count(where: \.isConnected)
    }

    public var answeredCount: Int {
        players.count { $0.isConnected && hasAnswered($0) }
    }

    public func hasAnswered(_ player: Player) -> Bool {
        round?.answers[player.id] != nil
    }

    public func start(name: String) async {
        guard listening == nil else { return }
        listening = Task { [weak self, events = host.events] in
            for await event in events {
                await self?.handle(event)
            }
        }
        await host.open(name: name)
    }

    public func stop() async {
        listening?.cancel()
        await host.close()
    }

    public func startRound() async {
        guard connectedCount > 0 else { return }
        let question = DemoQuestion.question(number: roundNumber)
        roundNumber += 1
        round = DemoRound(question: question)
        phase = .question(question)
        await broadcast(.question(question, answer: nil))
    }

    private func handle(_ event: HubHostEvent) async {
        switch event {
        case let .roomOpened(room):
            self.room = room
            problem = nil
        case let .listeningFailed(message):
            problem = message
        case let .playersChanged(players):
            self.players = players
            await finishRoundIfComplete()
        case let .playerConnected(player):
            await sendCurrentMessage(to: player.id)
        case let .received(payload, from: player):
            guard case let .answer(questionID, option) = try? payload.decode(PlayerMessage.self) else { return }
            round?.record(option, questionID: questionID, from: player)
            await finishRoundIfComplete()
        }
    }

    private func sendCurrentMessage(to player: PlayerID) async {
        if let payload = try? Payload(currentMessage(for: player)) {
            await host.send(payload, to: player)
        }
    }

    private func currentMessage(for player: PlayerID) -> HostMessage {
        switch phase {
        case .lobby: .lobby
        case let .question(question): .question(question, answer: round?.answers[player])
        case let .result(result): .result(result, answer: round?.answers[player])
        }
    }

    private func finishRoundIfComplete() async {
        guard case .question = phase, let round, round.isComplete(players: players) else { return }
        let finished = Phase.result(round.result)
        phase = finished
        for player in players where player.isConnected {
            // The next round may start while the results are being sent.
            guard phase == finished else { return }
            await sendCurrentMessage(to: player.id)
        }
    }

    private func broadcast(_ message: HostMessage) async {
        if let payload = try? Payload(message) {
            await host.broadcast(payload)
        }
    }
}
