import Foundation
@testable import LocalConnection
import Network
import Testing

/// Real TCP connections over loopback, without Bonjour.
@Suite(.timeLimit(.minutes(1)))
struct ConnectionTests {
    @Test func exchangesMessages() async throws {
        let table = try await Table()
        let phone = table.phone("Ola")
        await phone.join(table)
        #expect(await phone.waits { $0.last == .connected(table.hub) })
        #expect(await table.waits { $0.map(\.name) == ["Ola"] })

        #expect(try await phone.client.send(Payload("hi")))
        #expect(await table.log.waits { try $0.messages.map { try $0.decode(String.self) } == ["hi"] })
        try await table.host.broadcast(Payload("hello"))
        #expect(await phone.log.waits { try $0.messages.map { try $0.decode(String.self) } == ["hello"] })
    }

    @Test func refusesWrongCodeAndThenLocksOut() async throws {
        let table = try await Table()
        let phone = table.phone("Ola")
        let wrong = table.room.code == "0000" ? "1111" : "0000"
        for attempt in 1 ... HubConfiguration.maxCodeAttempts {
            await phone.join(table, code: wrong)
            #expect(await phone.log.waits { $0.failures.count == attempt })
        }
        await phone.join(table)
        #expect(await phone.log.waits { $0.failures.last == .rejected(.tooManyAttempts) })
        #expect(await phone.log.value.failures.first == .rejected(.wrongCode))
        #expect(await table.log.value.players.isEmpty)
    }

    @Test func refusesPlayersAboveLimit() async throws {
        let table = try await Table { $0.maxPlayers = 2 }
        for name in ["A", "B"] {
            let phone = table.phone(name)
            await phone.join(table)
            #expect(await phone.waits { $0.last == .connected(table.hub) })
        }
        let late = table.phone("C")
        await late.join(table)
        #expect(await late.log.waits { $0.failures == [.rejected(.roomFull)] })
    }

    @Test func leavingFreesThePlace() async throws {
        let table = try await Table { $0.maxPlayers = 1 }
        let first = table.phone("A")
        await first.join(table)
        #expect(await table.waits { $0.count == 1 })
        await first.client.leave()
        #expect(await table.waits(\.isEmpty))
        let second = table.phone("B")
        await second.join(table)
        #expect(await second.waits { $0.last == .connected(table.hub) })
    }

    @Test func returnsToTheSamePlaceAfterLosingConnection() async throws {
        let table = try await Table { $0.maxPlayers = 1 }
        let phone = table.phone("Ola")
        await phone.join(table)
        #expect(await table.waits { $0.count == 1 })

        await table.host.dropConnections()
        #expect(await phone.waits { $0.contains(.reconnecting(table.hub)) && $0.last == .connected(table.hub) })
        #expect(await table.log.waits { $0.connections == [phone.id, phone.id] })
        #expect(await table.waits { $0 == [Player(id: phone.id, name: "Ola")] })
    }

    @Test func leavingWhileReconnectingFreesThePlace() async throws {
        let table = try await Table()
        let phone = table.phone("Ola") { $0.timing.retry = .seconds(1) }
        await phone.join(table)
        #expect(await phone.waits { $0.last == .connected(table.hub) })
        await table.host.dropConnections()
        #expect(await phone.waits { $0.last == .reconnecting(table.hub) })
        #expect(await table.log.waits { $0.sawDisconnectedPlayer })
        await phone.client.leave()
        #expect(await table.waits(\.isEmpty))
        #expect(await phone.waits { $0.last == .searching })
    }

    @Test func playerRemovedWhileAwayDoesNotComeBack() async throws {
        let table = try await Table()
        let phone = table.phone("Ola") { $0.timing.retry = .seconds(1) }
        await phone.join(table)
        #expect(await phone.waits { $0.last == .connected(table.hub) })
        await table.host.dropConnections()
        #expect(await table.log.waits { $0.sawDisconnectedPlayer })
        await table.host.remove(phone.id)
        #expect(await phone.log.waits { $0.failures == [.rejected(.removed)] })
        #expect(await table.waits(\.isEmpty))

        // Joining again by hand is allowed.
        await phone.join(table)
        #expect(await phone.waits { $0.last == .connected(table.hub) })
    }

    @Test func secondDeviceWithTheSameIDReplacesTheFirst() async throws {
        let table = try await Table()
        let first = table.phone("Old")
        await first.join(table)
        #expect(await first.waits { $0.last == .connected(table.hub) })
        let second = table.phone("New", id: first.id)
        await second.join(table)
        #expect(await first.log.waits { $0.failures == [.rejected(.replaced)] })
        #expect(await second.waits { $0.last == .connected(table.hub) })
        #expect(await table.waits { $0.map(\.name) == ["New"] })
        #expect(await first.waits { $0.last == .searching })
    }

    @Test func removedPlayerIsToldWhy() async throws {
        let table = try await Table()
        let phone = table.phone("Ola")
        await phone.join(table)
        #expect(await phone.waits { $0.last == .connected(table.hub) })
        await table.host.remove(phone.id)
        #expect(await phone.log.waits { $0.failures == [.rejected(.removed)] })
        #expect(await phone.waits { $0.last == .searching })
    }

    @Test func closingTheRoomSendsPhonesBackToSearching() async throws {
        let table = try await Table()
        let phone = table.phone("Ola")
        await phone.join(table)
        #expect(await phone.waits { $0.last == .connected(table.hub) })
        await table.host.close()
        #expect(await phone.log.waits { $0.failures == [.rejected(.roomClosed)] })
        #expect(await phone.waits { $0.last == .searching })
    }

    @Test func dropsSilentConnections() async throws {
        let table = try await Table { $0.timing.handshake = .milliseconds(200) }
        let channel = PeerChannel(NWConnection(to: table.hub.endpoint, using: .tcp), timing: .init())
        channel.start()
        var events: [PeerChannel.Event] = []
        for await event in channel.events {
            events.append(event)
        }
        #expect(events == [.ready, .closed])
    }

    @Test func noticesSilenceOnAnOpenConnection() async throws {
        // The phone pings too rarely for the host, as if it had gone out of range.
        let table = try await Table {
            $0.timing.heartbeatInterval = .milliseconds(100)
            $0.timing.heartbeatTimeout = .milliseconds(300)
        }
        let phone = table.phone("Ola") { $0.timing.heartbeatInterval = .seconds(30) }
        await phone.join(table)
        #expect(await table.log.waits { $0.sawDisconnectedPlayer })
    }
}

// MARK: - Helpers

private struct Log {
    var players: [Player] = []
    var connections: [PlayerID] = []
    var sawDisconnectedPlayer = false
    var states: [HubClientState] = []
    var failures: [JoinFailure] = []
    var messages: [Payload] = []
}

private actor Recorder {
    private(set) var value = Log()

    func update(_ change: @Sendable (inout Log) -> Void) {
        change(&value)
    }

    func waits(_ condition: @Sendable (Log) throws -> Bool) async -> Bool {
        for _ in 0 ..< 500 {
            if (try? condition(value)) == true { return true }
            try? await Task.sleep(for: .milliseconds(10))
        }
        return false
    }
}

private struct Table {
    let host: HubHost
    let room: Room
    let hub: DiscoveredHub
    let log = Recorder()

    init(_ adjust: (inout HubConfiguration) -> Void = { _ in }) async throws {
        var configuration = HubConfiguration.loopback
        adjust(&configuration)
        host = HubHost(configuration: configuration)
        await host.open(name: "TV")

        var opened: Room?
        var iterator = host.events.makeAsyncIterator()
        // The second event means that the listener is ready.
        for _ in 0 ..< 2 {
            if case let .roomOpened(room) = await iterator.next() {
                opened = room
            }
        }
        room = try #require(opened)
        let port = try #require(await host.port)
        hub = DiscoveredHub(id: room.id, name: room.name, endpoint: .hostPort(host: "127.0.0.1", port: port))

        Task { [log, events = host.events] in
            for await event in events {
                await log.update {
                    switch event {
                    case let .playersChanged(players):
                        $0.players = players
                        $0.sawDisconnectedPlayer = $0.sawDisconnectedPlayer || players.contains { !$0.isConnected }
                    case let .playerConnected(player): $0.connections.append(player.id)
                    case let .received(payload, _): $0.messages.append(payload)
                    case .roomOpened, .listeningFailed: break
                    }
                }
            }
        }
    }

    func phone(_ name: String, id: PlayerID = PlayerID(), _ adjust: (inout HubConfiguration) -> Void = { _ in }) -> Phone {
        var configuration = HubConfiguration.loopback
        adjust(&configuration)
        return Phone(id: id, name: name, configuration: configuration)
    }

    func waits(_ condition: @Sendable ([Player]) -> Bool) async -> Bool {
        await log.waits { condition($0.players) }
    }
}

private struct Phone {
    let id: PlayerID
    let name: String
    let client: HubClient
    let log = Recorder()

    init(id: PlayerID, name: String, configuration: HubConfiguration) {
        self.id = id
        self.name = name
        client = HubClient(playerID: id, configuration: configuration)
        Task { [log, events = client.events] in
            for await event in events {
                await log.update {
                    switch event {
                    case let .stateChanged(state): $0.states.append(state)
                    case let .disconnected(failure): $0.failures.append(failure)
                    case let .received(payload): $0.messages.append(payload)
                    case .hubsChanged, .searchIssueChanged: break
                    }
                }
            }
        }
    }

    func join(_ table: Table, code: String? = nil) async {
        await client.join(table.hub, code: code ?? table.room.code, name: name)
    }

    func waits(_ condition: @Sendable ([HubClientState]) -> Bool) async -> Bool {
        await log.waits { condition($0.states) }
    }
}

private extension HubConfiguration {
    static var loopback: HubConfiguration {
        var configuration = HubConfiguration()
        configuration.includesPeerToPeer = false
        configuration.advertises = false
        configuration.timing.retry = .milliseconds(50)
        return configuration
    }
}
