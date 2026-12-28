import Foundation
@testable import LocalConnection
import Testing

struct WireTests {
    @Test func survivesEncoding() throws {
        let hello = Wire.hello(Wire.Hello(code: "0042", playerID: PlayerID(rawValue: "a"), name: "Ola\n🎲"))
        for wire in [hello, .welcome, .rejected(.roomFull), .message(Data([0x0A, 0xFF]))] {
            var framer = LineFramer()
            let lines = try framer.append(wire.encoded())
            #expect(try lines.map { try JSONDecoder().decode(Wire.self, from: $0) } == [wire])
        }
    }

    @Test func joinsSplitLinesAndSeparatesMergedOnes() throws {
        var framer = LineFramer()
        #expect(try framer.append(Data("on".utf8)).isEmpty)
        #expect(try framer.append(Data("e\ntwo\nthr".utf8)) == [Data("one".utf8), Data("two".utf8)])
        #expect(try framer.append(Data("ee\n".utf8)) == [Data("three".utf8)])
    }

    @Test func rejectsEndlessLine() throws {
        var framer = LineFramer(maxLength: 4)
        #expect(try framer.append(Data("1234".utf8)).isEmpty)
        #expect(throws: LineFramer.LineTooLong.self) { try framer.append(Data("5".utf8)) }
    }

    @Test func playerIDIsStable() {
        var saved: String?
        let first = PlayerID.persistent(load: { saved }, save: { saved = $0 })
        #expect(saved == first.rawValue)
        #expect(PlayerID.persistent(load: { saved }, save: { saved = $0 }) == first)
    }

    @Test func largestPayloadFitsInOneLine() throws {
        // 0xFF becomes "/" in Base64, which JSON may escape.
        let wire = Wire.message(Data(repeating: 0xFF, count: Payload.maxSize))
        var framer = LineFramer()
        #expect(try framer.append(wire.encoded()).count == 1)
    }

    @Test func refusesTooLargePayload() throws {
        // The encoded string is longer by two quotation marks.
        #expect(try Payload(String(repeating: "a", count: Payload.maxSize - 2)).data.count == Payload.maxSize)
        #expect(throws: Payload.TooLarge(size: Payload.maxSize + 1)) {
            try Payload(String(repeating: "a", count: Payload.maxSize - 1))
        }
    }

    @Test(arguments: [("0042", "0042"), ("٠٠٤٢", "0042"), ("12a 345", "1234"), ("十1½", "1"), ("", "")])
    func readsCodeFromInput(input: String, code: String) {
        #expect(Room.code(fromInput: input) == code)
    }

    @Test func roomCodeHasFourDigits() {
        for _ in 0 ..< 100 {
            #expect(Room.randomCode().wholeMatch(of: /[0-9]{4}/) != nil)
        }
    }
}
