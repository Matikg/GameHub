import Foundation

/// Identifies a phone across reconnects and app launches.
public struct PlayerID: Hashable, Codable, Sendable {
    public let rawValue: String

    public init(rawValue: String = UUID().uuidString) {
        self.rawValue = rawValue
    }

    /// Returns the identifier saved on this device, creating it on first use.
    ///
    /// It is kept in the keychain and never leaves the device. A backup restored on another phone
    /// would otherwise make both phones the same player.
    public static func persistent() -> PlayerID {
        persistent(load: DeviceKeychain.load, save: DeviceKeychain.save)
    }

    static func persistent(load: () -> String?, save: (String) -> Void) -> PlayerID {
        if let saved = load() {
            return PlayerID(rawValue: saved)
        }
        let new = PlayerID()
        save(new.rawValue)
        return new
    }
}

public struct Player: Identifiable, Hashable, Sendable {
    public let id: PlayerID
    public var name: String
    public var isConnected: Bool

    public init(id: PlayerID, name: String, isConnected: Bool = true) {
        self.id = id
        self.name = name
        self.isConnected = isConnected
    }
}
