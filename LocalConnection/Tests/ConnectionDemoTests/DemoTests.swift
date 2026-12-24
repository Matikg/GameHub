@testable import ConnectionDemo
@testable import LocalConnection
import Testing

struct DemoRoundTests {
    private let ola = Player(id: PlayerID(), name: "Ola")
    private let jan = Player(id: PlayerID(), name: "Jan")
    private var round = DemoRound(question: DemoQuestion(id: 7, text: "?", options: ["A", "B", "C"]))

    @Test mutating func completesWhenEveryoneAnswered() {
        round.record(0, questionID: 7, from: ola.id)
        #expect(!round.isComplete(players: [ola, jan]))
        round.record(2, questionID: 7, from: jan.id)
        #expect(round.isComplete(players: [ola, jan]))
        #expect(round.result.counts == [1, 0, 1])
    }

    @Test mutating func ignoresRepeatedLateAndInvalidAnswers() {
        round.record(1, questionID: 7, from: ola.id)
        round.record(2, questionID: 7, from: ola.id)
        round.record(1, questionID: 6, from: jan.id)
        round.record(3, questionID: 7, from: jan.id)
        #expect(round.answers == [ola.id: 1])
    }

    @Test mutating func doesNotWaitForDisconnectedPlayers() {
        var away = jan
        away.isConnected = false
        #expect(!round.isComplete(players: [away]))
        round.record(1, questionID: 7, from: ola.id)
        #expect(round.isComplete(players: [ola, away]))
    }
}

@MainActor
struct DemoModelTests {
    @Test func playerJoinsWithDisplayedCodeAndLeavesOnExit() async throws {
        var configuration = HubConfiguration()
        configuration.advertises = false
        configuration.includesPeerToPeer = false
        let host = HubHost(configuration: configuration)
        let tv = HostDemoModel(host: host)
        await tv.start(name: "TV")
        try #require(await waits {
            // Before the listener is ready, its port can still be zero.
            guard tv.room != nil, let port = await host.port else { return false }
            return port.rawValue != 0
        })
        let room = try #require(tv.room)
        #expect(room.code.count == 4)

        // Connect directly so the test doesn't depend on Bonjour discovery.
        let port = try #require(await host.port)
        let hub = DiscoveredHub(id: room.id, name: room.name, endpoint: .hostPort(host: "127.0.0.1", port: port))
        let phone = PlayerDemoModel(client: HubClient(playerID: PlayerID(), configuration: configuration))
        await phone.start()
        await phone.join(hub, code: room.code, name: "Ola")
        #expect(await waits { phone.state == .connected(hub) && tv.connectedCount == 1 })
        await phone.stop()
        #expect(await waits { tv.players.isEmpty })
        await tv.stop()
        #expect(await host.port == nil)
    }

    @Test func hostFinishesRoundWhenLastMissingPlayerDisconnects() async throws {
        let host = FakeHost()
        let model = HostDemoModel(host: host)
        await model.start(name: "TV")
        let ola = Player(id: PlayerID(), name: "Ola")
        var jan = Player(id: PlayerID(), name: "Jan")
        host.emit(.playersChanged([ola, jan]))
        #expect(await waits { model.connectedCount == 2 })

        await model.startRound()
        try host.emit(.received(Payload(PlayerMessage.answer(questionID: 0, option: 1)), from: ola.id))
        #expect(await waits { model.answeredCount == 1 })
        #expect(model.phase == .question(.question(number: 0)))

        jan.isConnected = false
        host.emit(.playersChanged([ola, jan]))
        let result = DemoResult(question: .question(number: 0), counts: [0, 1, 0])
        #expect(await waits { model.phase == .result(result) })
        // Each phone gets its own answer with the result.
        #expect(await waits { host.sent.payloads[ola.id] != nil })
        guard case .result(result, answer: 1) = try host.sent.payloads[ola.id]?.decode(HostMessage.self) else {
            Issue.record("Ola should get the result with the counted answer")
            return
        }
        #expect(host.sent.payloads[jan.id] == nil)
    }

    @Test func phoneKeepsFirstAnswerAndTakesOverStateFromHost() async throws {
        let client = FakeClient()
        let model = PlayerDemoModel(client: client)
        await model.start()
        let question = DemoQuestion.question(number: 0)
        try client.emit(.received(Payload(HostMessage.question(question, answer: nil))))
        #expect(await waits { model.phase == .question(question) })
        await model.choose(2)
        await model.choose(1)
        #expect(model.answer == 2)

        // After a reconnect the Apple TV says that the answer never arrived.
        try client.emit(.received(Payload(HostMessage.question(question, answer: nil))))
        #expect(await waits { model.answer == nil })
    }

    @Test func phoneShowsOnlyAnswerCountedInTheResult() async throws {
        let client = FakeClient()
        let model = PlayerDemoModel(client: client)
        await model.start()
        let first = DemoResult(question: .question(number: 0), counts: [0, 0, 1])
        try client.emit(.received(Payload(HostMessage.result(first, answer: 2))))
        #expect(await waits { model.phase == .result(first) })
        #expect(model.answer == 2)

        // The phone was away for the whole next round.
        let second = DemoResult(question: .question(number: 1), counts: [1, 0, 0])
        try client.emit(.received(Payload(HostMessage.result(second, answer: nil))))
        #expect(await waits { model.phase == .result(second) })
        #expect(model.answer == nil)
    }

    @Test func phoneCanAnswerAgainWhenSendingFailed() async throws {
        let client = FakeClient(isConnected: false)
        let model = PlayerDemoModel(client: client)
        await model.start()
        try client.emit(.received(Payload(HostMessage.question(.question(number: 0), answer: nil))))
        #expect(await waits { model.phase != .lobby })
        await model.choose(0)
        #expect(model.answer == nil)
    }

    private func waits(_ condition: @MainActor () async -> Bool) async -> Bool {
        for _ in 0 ..< 200 {
            if await condition() { return true }
            try? await Task.sleep(for: .milliseconds(5))
        }
        return false
    }
}

@MainActor
private final class SentPayloads {
    var payloads: [PlayerID: Payload] = [:]
}

@MainActor
private struct FakeHost: HubHosting {
    let sent = SentPayloads()
    nonisolated let events: AsyncStream<HubHostEvent>
    private let continuation: AsyncStream<HubHostEvent>.Continuation

    init() {
        (events, continuation) = AsyncStream.makeStream()
    }

    func emit(_ event: HubHostEvent) {
        continuation.yield(event)
    }

    func open(name _: String) async {}
    func close() async {}
    func send(_ payload: Payload, to player: PlayerID) async {
        sent.payloads[player] = payload
    }

    func broadcast(_: Payload) async {}
    func remove(_: PlayerID) async {}
}

private struct FakeClient: HubConnecting {
    let events: AsyncStream<HubClientEvent>
    private let continuation: AsyncStream<HubClientEvent>.Continuation
    private let isConnected: Bool

    init(isConnected: Bool = true) {
        self.isConnected = isConnected
        (events, continuation) = AsyncStream.makeStream()
    }

    func emit(_ event: HubClientEvent) {
        continuation.yield(event)
    }

    func startSearching() async {}
    func join(_: DiscoveredHub, code _: String, name _: String) async {}
    func leave() async {}
    func stop() async {}
    func send(_: Payload) async -> Bool {
        isConnected
    }
}
