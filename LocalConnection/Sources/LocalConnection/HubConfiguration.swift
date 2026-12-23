import Foundation
import Network

public struct HubConfiguration: Sendable {
    /// Must match `NSBonjourServices` in the Info.plist of both apps.
    public var serviceType = "_gamehub._tcp"
    public var maxPlayers = 8
    /// Connects devices directly when they do not share a Wi-Fi network.
    public var includesPeerToPeer = true

    var advertises = true
    var timing = Timing()

    public init() {}

    struct Timing {
        /// How long the Apple TV waits for a new connection to introduce itself.
        var handshake: Duration = .seconds(5)
        /// How long a phone waits for the Apple TV to accept it. Peer-to-peer links need a while to come up.
        var join: Duration = .seconds(10)
        var heartbeatInterval: Duration = .seconds(2)
        var heartbeatTimeout: Duration = .seconds(8)
        var retry: Duration = .seconds(1)
        var discoveryRestart: Duration = .seconds(2)
        /// How long a disconnected player keeps their place.
        var reconnectGrace: Duration = .seconds(300)
        var codeLockout: Duration = .seconds(30)
    }

    /// Wrong codes allowed from one address before it is locked out.
    static let maxCodeAttempts = 5

    var parameters: NWParameters {
        let tcp = NWProtocolTCP.Options()
        tcp.noDelay = true
        let parameters = NWParameters(tls: nil, tcp: tcp)
        parameters.includePeerToPeer = includesPeerToPeer
        return parameters
    }
}
