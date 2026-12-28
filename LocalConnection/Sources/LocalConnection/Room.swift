import Foundation
import Network

/// The room opened by the Apple TV.
public struct Room: Hashable, Sendable {
    /// Stays the same when the listener restarts, so that phones can find the room again.
    public let id: String
    public let code: String
    /// The name phones see. Bonjour may change it when another device already uses the requested one.
    public internal(set) var name: String

    public init(id: String = UUID().uuidString, code: String = Room.randomCode(), name: String) {
        self.id = id
        self.code = code
        self.name = name
    }

    public static func randomCode() -> String {
        String(format: "%04d", Int.random(in: 0 ... 9999))
    }

    /// Keeps up to four digits of what the user typed. Keyboards may enter digits of other scripts, such as "٤".
    public static func code(fromInput input: String) -> String {
        input.compactMap(\.wholeNumberValue)
            .filter { 0 ... 9 ~= $0 }
            .prefix(4)
            .map(String.init)
            .joined()
    }
}

/// An Apple TV found by a phone.
public struct DiscoveredHub: Identifiable, Hashable, Sendable {
    public let id: String
    public let name: String
    let endpoint: NWEndpoint
}
