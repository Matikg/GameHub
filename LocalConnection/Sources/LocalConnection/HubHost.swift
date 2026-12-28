import Foundation
import Network

public enum HubHostEvent: Sendable {
    /// Sent when the room opens and again when Bonjour changes its name or the listener recovers.
    case roomOpened(Room)
    case playersChanged([Player])
    /// Sent every time a player connects, also after a reconnect. Send them the current game state,
    /// because messages sent while they were away are lost.
    case playerConnected(Player)
    case received(Payload, from: PlayerID)
    /// Phones cannot join for now. The host keeps retrying.
    case listeningFailed(String)
}

/// The Apple TV side of the connection.
public protocol HubHosting: Sendable {
    /// Supports a single consumer.
    var events: AsyncStream<HubHostEvent> { get }

    func open(name: String) async
    func close() async
    /// Does nothing when the player is disconnected.
    func send(_ payload: Payload, to player: PlayerID) async
    func broadcast(_ payload: Payload) async
    func remove(_ player: PlayerID) async
}

public actor HubHost: HubHosting {
    public nonisolated let events: AsyncStream<HubHostEvent>

    private struct FailedCodes {
        var count = 0
        var lockedUntil: ContinuousClock.Instant?
    }

    private let continuation: AsyncStream<HubHostEvent>.Continuation
    private let configuration: HubConfiguration
    private var room: Room?
    private var listener: NWListener?
    private var players: [Player] = []
    private var channels: [PlayerID: PeerChannel] = [:]
    /// Connections that have not introduced themselves yet.
    private var pending: [ObjectIdentifier: PeerChannel] = [:]
    private var removals: [PlayerID: Task<Void, Never>] = [:]
    private var failedCodes: [String: FailedCodes] = [:]
    /// Players removed while disconnected. They are told when their phone tries to come back.
    private var removedWhileAway: Set<PlayerID> = []

    public init(configuration: HubConfiguration = HubConfiguration()) {
        self.configuration = configuration
        (events, continuation) = AsyncStream.makeStream()
    }

    /// Used by tests.
    var port: NWEndpoint.Port? {
        listener?.port
    }

    /// Breaks all connections without a word, as a lost network would. Used by tests.
    func dropConnections() {
        channels.values.forEach { $0.close() }
    }

    public func open(name: String) {
        guard room == nil else { return }
        let room = Room(name: name)
        self.room = room
        continuation.yield(.roomOpened(room))
        startListener()
    }

    public func close() {
        guard room != nil else { return }
        room = nil
        listener?.cancel()
        listener = nil
        pending.values.forEach { $0.close() }
        pending = [:]
        channels.values.forEach { $0.close(after: .rejected(.roomClosed)) }
        channels = [:]
        removals.values.forEach { $0.cancel() }
        removals = [:]
        failedCodes = [:]
        removedWhileAway = []
        players = []
        continuation.yield(.playersChanged([]))
    }

    public func send(_ payload: Payload, to player: PlayerID) {
        channels[player]?.send(.message(payload.data))
    }

    public func broadcast(_ payload: Payload) {
        channels.values.forEach { $0.send(.message(payload.data)) }
    }

    public func remove(_ player: PlayerID) {
        if let channel = channels.removeValue(forKey: player) {
            channel.close(after: .rejected(.removed))
        } else if players.contains(where: { $0.id == player }) {
            removedWhileAway.insert(player)
        }
        forget(player)
    }

    // MARK: - Listening

    private func startListener() {
        guard let room else { return }
        do {
            let listener = try NWListener(using: configuration.parameters)
            if configuration.advertises {
                listener.service = NWListener.Service(
                    name: room.name,
                    type: configuration.serviceType,
                    txtRecord: NWTXTRecord([HubClient.roomIDKey: room.id])
                )
            }
            listener.newConnectionHandler = { [weak self] connection in
                Task { await self?.accept(connection) }
            }
            listener.stateUpdateHandler = { [weak self, weak listener] _ in
                Task { await self?.listenerStateChanged(listener) }
            }
            listener.serviceRegistrationUpdateHandler = { [weak self] change in
                guard case let .add(.service(name, _, _, _)) = change else { return }
                Task { await self?.registered(as: name) }
            }
            self.listener = listener
            listener.start(queue: DispatchQueue(label: "LocalConnection.listener"))
        } catch {
            restartListener(after: error)
        }
    }

    private func listenerStateChanged(_ source: NWListener?) {
        guard let source, source === listener, let room else { return }
        switch source.state {
        case .ready:
            continuation.yield(.roomOpened(room))
        case let .waiting(error):
            // The listener recovers by itself and becomes ready again.
            continuation.yield(.listeningFailed(error.localizedDescription))
        case let .failed(error):
            restartListener(after: error)
        default:
            break
        }
    }

    private func registered(as name: String) {
        guard var room, room.name != name else { return }
        room.name = name
        self.room = room
        continuation.yield(.roomOpened(room))
    }

    private func restartListener(after error: any Error) {
        listener?.cancel()
        listener = nil
        continuation.yield(.listeningFailed(error.localizedDescription))
        let roomID = room?.id
        Task {
            try? await Task.sleep(for: configuration.timing.discoveryRestart)
            if room?.id == roomID, listener == nil {
                startListener()
            }
        }
    }

    // MARK: - Players

    private func accept(_ connection: NWConnection) {
        // The limit keeps silent connections from piling up.
        guard room != nil, pending.count < configuration.maxPlayers * 2 else {
            connection.cancel()
            return
        }
        let channel = PeerChannel(connection, timing: configuration.timing)
        pending[ObjectIdentifier(channel)] = channel
        channel.start()
        Task {
            var player: PlayerID?
            for await event in channel.events {
                switch event {
                case .ready:
                    break
                case let .received(.hello(hello)):
                    if player == nil, admit(hello, on: channel) {
                        player = hello.playerID
                    }
                case let .received(wire):
                    if let player {
                        handle(wire, from: player, on: channel)
                    }
                case .closed:
                    pending[ObjectIdentifier(channel)] = nil
                    if let player {
                        disconnected(player, channel)
                    }
                }
            }
        }
        Task {
            try? await Task.sleep(for: configuration.timing.handshake)
            if pending[ObjectIdentifier(channel)] != nil {
                channel.close()
            }
        }
    }

    private func admit(_ hello: Wire.Hello, on channel: PeerChannel) -> Bool {
        // Missing when an earlier hello on this connection was already refused.
        guard pending.removeValue(forKey: ObjectIdentifier(channel)) != nil else { return false }
        if let rejection = rejection(for: hello, from: channel.remoteAddress) {
            channel.close(after: .rejected(rejection))
            return false
        }
        let player = Player(id: hello.playerID, name: String(hello.name.prefix(30)))
        removals.removeValue(forKey: player.id)?.cancel()
        // Without a reason, another phone with the same identifier would reconnect and take the place back.
        channels.updateValue(channel, forKey: player.id)?.close(after: .rejected(.replaced))
        if let index = players.firstIndex(where: { $0.id == player.id }) {
            players[index] = player
        } else {
            players.append(player)
        }
        channel.send(.welcome)
        continuation.yield(.playersChanged(players))
        continuation.yield(.playerConnected(player))
        return true
    }

    private func rejection(for hello: Wire.Hello, from address: String) -> JoinRejection? {
        guard hello.protocolVersion == Wire.protocolVersion else { return .incompatibleVersion }
        var failures = failedCodes[address] ?? FailedCodes()
        if let lockedUntil = failures.lockedUntil {
            guard ContinuousClock.now >= lockedUntil else { return .tooManyAttempts }
            failures = FailedCodes()
        }
        guard hello.code == room?.code else {
            failures.count += 1
            if failures.count >= HubConfiguration.maxCodeAttempts {
                failures.lockedUntil = .now + configuration.timing.codeLockout
            }
            failedCodes[address] = failures
            return .wrongCode
        }
        failedCodes[address] = nil
        if removedWhileAway.remove(hello.playerID) != nil { return .removed }
        let isReturning = players.contains { $0.id == hello.playerID }
        return isReturning || players.count < configuration.maxPlayers ? nil : .roomFull
    }

    private func handle(_ wire: Wire, from player: PlayerID, on channel: PeerChannel) {
        guard channels[player] === channel else { return }
        switch wire {
        case let .message(data):
            continuation.yield(.received(Payload(data: data), from: player))
        case .leave:
            channels.removeValue(forKey: player)?.close()
            forget(player)
        default:
            break
        }
    }

    private func disconnected(_ player: PlayerID, _ channel: PeerChannel) {
        // A newer connection of the same player may have replaced this one.
        guard channels[player] === channel else { return }
        channels[player] = nil
        guard let index = players.firstIndex(where: { $0.id == player }) else { return }
        players[index].isConnected = false
        continuation.yield(.playersChanged(players))
        removals[player] = Task {
            try? await Task.sleep(for: configuration.timing.reconnectGrace)
            if !Task.isCancelled {
                forget(player)
            }
        }
    }

    private func forget(_ player: PlayerID) {
        removals.removeValue(forKey: player)?.cancel()
        guard players.contains(where: { $0.id == player }) else { return }
        players.removeAll { $0.id == player }
        continuation.yield(.playersChanged(players))
    }
}
