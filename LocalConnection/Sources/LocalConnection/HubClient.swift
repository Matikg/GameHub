import Foundation
import Network

public enum HubClientState: Hashable, Sendable {
    case idle
    case searching
    case joining(DiscoveredHub)
    case connected(DiscoveredHub)
    /// The connection dropped and is being restored. Ends with `.connected`, a rejection or `leave()`.
    case reconnecting(DiscoveredHub)
}

public enum JoinFailure: Hashable, Sendable {
    case rejected(JoinRejection)
    case unreachable
}

public enum SearchIssue: Hashable, Sendable {
    /// The user has to allow local network access in Settings.
    case localNetworkDenied
    case other(String)
}

public enum HubClientEvent: Sendable {
    case stateChanged(HubClientState)
    case hubsChanged([DiscoveredHub])
    /// `nil` means that searching works again.
    case searchIssueChanged(SearchIssue?)
    /// Joining failed or the Apple TV ended the connection. The client is searching again.
    case disconnected(JoinFailure)
    case received(Payload)
}

/// The phone side of the connection.
public protocol HubConnecting: Sendable {
    /// Supports a single consumer.
    var events: AsyncStream<HubClientEvent> { get }

    func startSearching() async
    func join(_ hub: DiscoveredHub, code: String, name: String) async
    /// Leaves the room for good, giving up the player's place, and goes back to searching.
    func leave() async
    func stop() async
    /// Returns `false` when there is no connection and the message was not sent.
    @discardableResult
    func send(_ payload: Payload) async -> Bool
}

public actor HubClient: HubConnecting {
    static let roomIDKey = "room"

    public nonisolated let events: AsyncStream<HubClientEvent>

    private struct Session {
        var hub: DiscoveredHub
        let code: String
        let name: String
    }

    private let continuation: AsyncStream<HubClientEvent>.Continuation
    private let playerID: PlayerID
    private let configuration: HubConfiguration
    private var state = HubClientState.idle
    private var browser: NWBrowser?
    private var hubs: [DiscoveredHub] = []
    private var session: Session?
    private var channel: PeerChannel?
    /// Tells the Apple TV about leaving a room whose connection was lost.
    private var farewell: Task<Void, Never>?

    public init(playerID: PlayerID, configuration: HubConfiguration = HubConfiguration()) {
        self.playerID = playerID
        self.configuration = configuration
        (events, continuation) = AsyncStream.makeStream()
    }

    public func startSearching() {
        guard state == .idle else { return }
        change(to: .searching)
        startBrowser()
    }

    public func join(_ hub: DiscoveredHub, code: String, name: String) {
        // A farewell to the same room would push out the new connection.
        farewell?.cancel()
        farewell = nil
        if let session, session.hub.id != hub.id {
            sayFarewellIfDisconnected(session)
        }
        endSession()
        session = Session(hub: hub, code: code, name: name)
        change(to: .joining(hub))
        dial()
    }

    public func leave() {
        guard let session else { return }
        sayFarewellIfDisconnected(session)
        endSession()
        change(to: .searching)
        startBrowser()
    }

    public func stop() {
        endSession()
        stopBrowser()
        change(to: .idle)
    }

    @discardableResult
    public func send(_ payload: Payload) -> Bool {
        guard case .connected = state, let channel else { return false }
        channel.send(.message(payload.data))
        return true
    }

    private func change(to newState: HubClientState) {
        guard state != newState else { return }
        state = newState
        continuation.yield(.stateChanged(newState))
    }

    // MARK: - Searching

    private func startBrowser() {
        guard browser == nil, configuration.advertises else { return }
        let browser = NWBrowser(
            for: .bonjourWithTXTRecord(type: configuration.serviceType, domain: nil),
            using: configuration.parameters
        )
        browser.browseResultsChangedHandler = { [weak self, weak browser] _, _ in
            Task { await self?.resultsChanged(browser) }
        }
        browser.stateUpdateHandler = { [weak self, weak browser] _ in
            Task { await self?.browserStateChanged(browser) }
        }
        self.browser = browser
        browser.start(queue: DispatchQueue(label: "LocalConnection.browser"))
    }

    private func stopBrowser() {
        browser?.cancel()
        browser = nil
        hubs = []
        continuation.yield(.hubsChanged([]))
    }

    /// Reads the current results, because tasks started by consecutive callbacks may run out of order.
    private func resultsChanged(_ source: NWBrowser?) {
        guard let source, source === browser else { return }
        hubs = source.browseResults.compactMap(DiscoveredHub.init(result:)).sorted { ($0.name, $0.id) < ($1.name, $1.id) }
        continuation.yield(.hubsChanged(hubs))
    }

    private func browserStateChanged(_ source: NWBrowser?) {
        guard let source, source === browser else { return }
        switch source.state {
        case .ready:
            continuation.yield(.searchIssueChanged(nil))
        case let .waiting(error):
            continuation.yield(.searchIssueChanged(SearchIssue(error)))
        case let .failed(error):
            continuation.yield(.searchIssueChanged(SearchIssue(error)))
            stopBrowser()
            Task {
                try? await Task.sleep(for: configuration.timing.discoveryRestart)
                switch state {
                case .searching, .joining, .reconnecting: startBrowser()
                case .idle, .connected: break
                }
            }
        default:
            break
        }
    }

    // MARK: - Connecting

    private func dial() {
        guard let session else { return }
        let channel = PeerChannel(
            NWConnection(to: session.hub.endpoint, using: configuration.parameters),
            timing: configuration.timing
        )
        self.channel = channel
        channel.start()
        Task {
            for await event in channel.events {
                handle(event, from: channel)
            }
        }
        Task {
            try? await Task.sleep(for: configuration.timing.join)
            if self.channel === channel, !isConnected {
                channel.close()
            }
        }
    }

    private var isConnected: Bool {
        if case .connected = state { true } else { false }
    }

    private func handle(_ event: PeerChannel.Event, from source: PeerChannel) {
        guard source === channel, let session else { return }
        switch event {
        case .ready:
            source.send(.hello(Wire.Hello(code: session.code, playerID: playerID, name: session.name)))
        case .received(.welcome):
            stopBrowser()
            change(to: .connected(session.hub))
        case let .received(.rejected(reason)):
            source.close()
            // The code was right before, so the Apple TV must have opened a new room.
            if case .reconnecting = state, reason == .wrongCode {
                fail(.rejected(.roomClosed))
            } else {
                fail(.rejected(reason))
            }
        case let .received(.message(data)):
            continuation.yield(.received(Payload(data: data)))
        case .received:
            break
        case .closed:
            channel = nil
            if case .joining = state {
                fail(.unreachable)
            } else {
                reconnect(session)
            }
        }
    }

    private func fail(_ failure: JoinFailure) {
        channel = nil
        session = nil
        change(to: .searching)
        continuation.yield(.disconnected(failure))
        startBrowser()
    }

    private func reconnect(_ session: Session) {
        change(to: .reconnecting(session.hub))
        startBrowser()
        Task {
            try? await Task.sleep(for: configuration.timing.retry)
            // The user may have left or joined another room in the meantime.
            guard case .reconnecting(session.hub) = state, channel == nil else { return }
            // The Apple TV may have come back under a different Bonjour name.
            if let current = hubs.first(where: { $0.id == session.hub.id }) {
                self.session?.hub = current
                change(to: .reconnecting(current))
            }
            dial()
        }
    }

    private func endSession() {
        // Also while joining, because the Apple TV may have already accepted the player.
        channel?.close(after: .leave)
        channel = nil
        session = nil
    }

    // MARK: - Leaving without a connection

    private func sayFarewellIfDisconnected(_ session: Session) {
        guard case .reconnecting = state else { return }
        farewell?.cancel()
        farewell = Task {
            // Later the Apple TV gives up the place by itself.
            let deadline = ContinuousClock.now + configuration.timing.reconnectGrace
            while !Task.isCancelled, ContinuousClock.now < deadline {
                if await deliverFarewell(session) { return }
                try? await Task.sleep(for: configuration.timing.retry)
            }
        }
    }

    /// Joins once more only to leave. Returns `false` when the Apple TV could not be reached.
    private func deliverFarewell(_ session: Session) async -> Bool {
        let hub = hubs.first { $0.id == session.hub.id } ?? session.hub
        let channel = PeerChannel(
            NWConnection(to: hub.endpoint, using: configuration.parameters),
            timing: configuration.timing
        )
        let timeout = Task {
            try await Task.sleep(for: configuration.timing.join)
            channel.close()
        }
        defer { timeout.cancel() }
        channel.start()
        return await withTaskCancellationHandler {
            for await event in channel.events {
                switch event {
                case .ready:
                    channel.send(.hello(Wire.Hello(code: session.code, playerID: playerID, name: session.name)))
                case .received(.welcome):
                    channel.close(after: .leave)
                    return true
                case let .received(.rejected(reason)):
                    channel.close()
                    return reason != .tooManyAttempts
                case .received, .closed:
                    break
                }
            }
            return false
        } onCancel: {
            channel.close()
        }
    }
}

private extension DiscoveredHub {
    init?(result: NWBrowser.Result) {
        guard case let .service(name, _, _, _) = result.endpoint else { return nil }
        var id = name
        if case let .bonjour(record) = result.metadata, let roomID = record[HubClient.roomIDKey] {
            id = roomID
        }
        self.init(id: id, name: name, endpoint: result.endpoint)
    }
}

private extension SearchIssue {
    init(_ error: NWError) {
        if case let .dns(code) = error, code == kDNSServiceErr_PolicyDenied {
            self = .localNetworkDenied
        } else {
            self = .other(error.localizedDescription)
        }
    }
}
