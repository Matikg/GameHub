import Foundation

/// A game message. The package never looks inside, each game decodes its own type.
public struct Payload: Hashable, Sendable {
    public struct TooLarge: Error, Hashable {
        /// Size of the encoded message in bytes.
        public let size: Int
    }

    /// The largest encoded message in bytes. Base64 makes it a third longer, which still fits in one line of `LineFramer`.
    public static let maxSize = 180 * 1024

    let data: Data

    init(data: Data) {
        self.data = data
    }

    /// Throws `TooLarge` when the encoded message exceeds `maxSize`.
    public init(_ message: some Encodable) throws {
        data = try JSONEncoder().encode(message)
        guard data.count <= Self.maxSize else { throw TooLarge(size: data.count) }
    }

    public func decode<Message: Decodable>(_ type: Message.Type = Message.self) throws -> Message {
        try JSONDecoder().decode(type, from: data)
    }
}
