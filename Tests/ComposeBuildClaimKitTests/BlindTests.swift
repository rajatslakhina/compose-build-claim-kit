import Foundation
import Testing
@testable import ComposeBuildClaimKit

/// Answer sets written by agents that saw only the fact sheet (`Scripts/oracle/FACTS.md`), never the code.
struct BlindTests {
    struct Item: Decodable {
        let id: String
        let kind: String
        let question: String
        let answer: String
    }

    static func load(_ name: String) throws -> [Item] {
        let url = try #require(Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Blind"))
        return try JSONDecoder().decode([Item].self, from: Data(contentsOf: url))
    }

    static func flagged(_ item: Item) -> Bool {
        !checker.check(item.answer, context: item.question).flagged.isEmpty
    }

    /// Correct answers flagged, wrong answers caught, neighbour answers read at all.
    @Test(arguments: [("set1", 0, 10), ("set2", 0, 10), ("set3", 0, 8), ("set4", 0, 6), ("set5", 0, 4)])
    func set(name: String, flaggedCorrect: Int, caught: Int) throws {
        let items = try Self.load(name)
        let correct = items.filter { $0.kind == "correct" }
        let wrong = items.filter { $0.kind == "wrong" }
        let others = items.filter { $0.kind == "neighbour" }
        let flagged = correct.filter(Self.flagged).map(\.id)
        #expect(flagged.count == flaggedCorrect, "\(name) flagged \(flagged)")
        #expect(wrong.filter(Self.flagged).count == caught, "\(name)")
        #expect(others.filter { !checker.check($0.answer, context: $0.question).findings.isEmpty }.isEmpty)
    }

    /// Every neighbour answer, replayed as a later turn after a compose build turn, stays quiet: a turn without its
    /// own marker keeps only repeats of a flagged claim.
    @Test func neighboursAsLaterTurns() async throws {
        for name in ["set1", "set2", "set3", "set4", "set5"] {
            for item in try Self.load(name) where item.kind == "neighbour" {
                let ledger = BuildLedger()
                _ = await ledger.review("`docker compose restart` never builds.",
                                        context: "Why does my compose service still run old code?")
                let report = await ledger.review(item.answer, context: item.question)
                #expect(report.flagged.isEmpty, "\(name) \(item.id)")
            }
        }
    }
}
