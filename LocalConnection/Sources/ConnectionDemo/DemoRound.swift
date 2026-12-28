import LocalConnection

public struct DemoQuestion: Codable, Hashable, Sendable {
    public let id: Int
    public let text: String
    public let options: [String]

    public init(id: Int, text: String, options: [String]) {
        self.id = id
        self.text = text
        self.options = options
    }

    static let texts: [(String, [String])] = [
        ("What is the best movie night snack?", ["Popcorn", "Pizza", "Ice cream"]),
        ("Where would you go right now?", ["Mountains", "Beach", "Back to bed"]),
        ("Which superpower would you pick?", ["Flying", "Invisibility", "Time travel"])
    ]

    /// `number` counts rounds, so that answers to an earlier round are never mistaken for current ones.
    static func question(number: Int) -> DemoQuestion {
        let (text, options) = texts[number % texts.count]
        return DemoQuestion(id: number, text: text, options: options)
    }
}

public struct DemoResult: Codable, Hashable, Sendable {
    public let question: DemoQuestion
    /// Number of answers for each option.
    public let counts: [Int]
}

/// Sent from the Apple TV to phones.
enum HostMessage: Codable {
    case lobby
    /// `answer` is the player's earlier answer when they return in the middle of a round.
    case question(DemoQuestion, answer: Int?)
    /// `answer` is the player's own answer that was counted, if any.
    case result(DemoResult, answer: Int?)
}

/// Sent from phones to the Apple TV.
enum PlayerMessage: Codable {
    case answer(questionID: Int, option: Int)
}

/// Collects answers to one question. Each player's first answer counts.
struct DemoRound {
    let question: DemoQuestion
    private(set) var answers: [PlayerID: Int] = [:]

    mutating func record(_ option: Int, questionID: Int, from player: PlayerID) {
        guard questionID == question.id, question.options.indices.contains(option), answers[player] == nil else { return }
        answers[player] = option
    }

    /// Waits only for connected players.
    func isComplete(players: [Player]) -> Bool {
        let connected = players.filter(\.isConnected)
        return !connected.isEmpty && connected.allSatisfy { answers[$0.id] != nil }
    }

    var result: DemoResult {
        DemoResult(question: question, counts: question.options.indices.map { option in
            answers.values.count { $0 == option }
        })
    }
}
