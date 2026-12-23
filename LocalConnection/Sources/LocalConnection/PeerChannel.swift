import Foundation
import Network
import Synchronization

/// One TCP connection that exchanges `Wire` values and closes itself when the other side goes silent.
final class PeerChannel: Sendable {
    enum Event: Equatable {
        case ready
        case received(Wire)
        case closed
    }

    private struct State {
        var framer = LineFramer()
        var lastReceived = ContinuousClock.now
        var heartbeat: Task<Void, Never>?
    }

    /// Always ends with `.closed`.
    let events: AsyncStream<Event>
    /// The other device's address, without the port, which differs between connections.
    let remoteAddress: String

    private let continuation: AsyncStream<Event>.Continuation
    private let connection: NWConnection
    private let timing: HubConfiguration.Timing
    private let state = Mutex(State())

    init(_ connection: NWConnection, timing: HubConfiguration.Timing) {
        self.connection = connection
        self.timing = timing
        if case let .hostPort(host, _) = connection.endpoint {
            remoteAddress = "\(host)"
        } else {
            remoteAddress = "\(connection.endpoint)"
        }
        (events, continuation) = AsyncStream.makeStream()
    }

    func start() {
        connection.stateUpdateHandler = { [self] newState in
            switch newState {
            case .ready:
                continuation.yield(.ready)
                startHeartbeat()
                receive()
            case .failed:
                connection.cancel()
            case .cancelled:
                state.withLock { $0.heartbeat?.cancel() }
                continuation.yield(.closed)
                continuation.finish()
            default:
                // `.waiting` is ended by the handshake or join timeout.
                break
            }
        }
        connection.start(queue: DispatchQueue(label: "LocalConnection.channel"))
    }

    func close() {
        connection.cancel()
    }

    /// Closes after a moment, so that the last message still gets through.
    func close(after last: Wire) {
        send(last)
        Task {
            try? await Task.sleep(for: .seconds(1))
            close()
        }
    }

    func send(_ wire: Wire) {
        guard let data = try? wire.encoded() else { return }
        connection.send(content: data, completion: .contentProcessed { [connection] error in
            if error != nil {
                connection.cancel()
            }
        })
    }

    private func receive() {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 64 * 1024) { [self] data, _, isComplete, error in
            if let data, !data.isEmpty {
                do {
                    let lines = try state.withLock { state in
                        state.lastReceived = .now
                        return try state.framer.append(data)
                    }
                    for line in lines {
                        // Skips values added by a newer version.
                        if let wire = try? JSONDecoder().decode(Wire.self, from: line), wire != .ping {
                            continuation.yield(.received(wire))
                        }
                    }
                } catch {
                    connection.cancel()
                    return
                }
            }
            if isComplete || error != nil {
                connection.cancel()
            } else {
                receive()
            }
        }
    }

    private func startHeartbeat() {
        let task = Task { [weak self, timing] in
            while !Task.isCancelled {
                try? await Task.sleep(for: timing.heartbeatInterval)
                guard !Task.isCancelled, let self else { return }
                let lastReceived = state.withLock { $0.lastReceived }
                if ContinuousClock.now - lastReceived > timing.heartbeatTimeout {
                    close()
                    return
                }
                send(.ping)
            }
        }
        state.withLock {
            $0.lastReceived = .now
            $0.heartbeat = task
        }
    }
}
