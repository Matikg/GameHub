import Foundation

/// Everything sent over the network: JSON, one value per line.
enum Wire: Codable, Equatable {
    /// Bump with every incompatible change to `Wire`.
    static let protocolVersion = 1

    case hello(Hello)
    case welcome
    case rejected(JoinRejection)
    case ping
    case leave
    case message(Data)

    /// Keep the existing fields when changing the protocol, so that an older app can still be told to update.
    struct Hello: Codable, Equatable {
        var protocolVersion = Wire.protocolVersion
        let code: String
        let playerID: PlayerID
        let name: String
    }

    func encoded() throws -> Data {
        let encoder = JSONEncoder()
        // Escaping could double the length of Base64 data.
        encoder.outputFormatting = .withoutEscapingSlashes
        return try encoder.encode(self) + [LineFramer.separator]
    }
}

/// Why the Apple TV refused or ended a phone's connection.
public enum JoinRejection: String, Codable, Sendable {
    case wrongCode
    case tooManyAttempts
    case roomFull
    case incompatibleVersion
    case removed
    case roomClosed
    /// Another device joined as the same player.
    case replaced
}

/// Splits a TCP byte stream into lines.
struct LineFramer {
    struct LineTooLong: Error {}

    static let separator: UInt8 = 0x0A
    private let maxLength: Int
    private var buffer = Data()

    init(maxLength: Int = 256 * 1024) {
        self.maxLength = maxLength
    }

    mutating func append(_ data: Data) throws -> [Data] {
        buffer.append(data)
        var lines: [Data] = []
        while let end = buffer.firstIndex(of: Self.separator) {
            lines.append(Data(buffer[buffer.startIndex ..< end]))
            buffer = Data(buffer[(end + 1)...])
        }
        guard buffer.count <= maxLength, lines.allSatisfy({ $0.count <= maxLength }) else { throw LineTooLong() }
        return lines
    }
}
