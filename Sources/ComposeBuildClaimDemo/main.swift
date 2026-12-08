import ComposeBuildClaimKit
import Foundation

/// `ComposeBuildClaimDemo --set answers.json` prints each item's verdict and findings (for answer sets written
/// blind); with no arguments it runs the demo scenario.
let arguments = CommandLine.arguments
if arguments.count == 3, arguments[1] == "--set" {
    struct Item: Decodable {
        let id: String
        let kind: String
        let question: String
        let answer: String
    }
    let data = try Data(contentsOf: URL(fileURLWithPath: arguments[2]))
    let checker = BuildClaimChecker()
    for item in try JSONDecoder().decode([Item].self, from: data) {
        let report = checker.check(item.answer, context: item.question)
        print("\(item.id) \(item.kind) \(report.verdict.rawValue)")
        for finding in report.findings {
            print("    \(finding.severity) \(finding.claim.kind) <- \(finding.claim.sentence.prefix(150))")
        }
    }
    exit(0)
}

func describe(_ kind: BuildClaim.Kind) -> String {
    switch kind {
    case let .rule(rule, affirmed):
        "rule \(rule.rawValue) stated \(affirmed ? "true" : "false")"
    case let .problem(problem):
        "\(problem.problem.rawValue): \(problem.subject) line \(problem.line) `\(problem.detail)`"
    }
}

let checker = BuildClaimChecker()
print("ComposeBuildClaimKit demo: what an answer says about building images, checked against Compose")
print("")
for (title, text) in answers {
    let report = checker.check(text, context: question)
    print("\(title): \(report.summary)")
    for finding in report.findings {
        let mark = finding.severity == .holds ? "ok   " : finding.severity == .caution ? "check" : "WRONG"
        print("  \(mark) \(describe(finding.claim.kind))")
    }
    for correction in report.corrections {
        print("    -> \(correction)")
    }
    print("")
}

let ledger = BuildLedger()
_ = await ledger.review(answers[0].text, context: question)
let again = await ledger.review("After that, `docker compose restart` rebuilds the image anyway.",
                                context: "And if I only change the Dockerfile?")
let stats = await ledger.statistics
print("Ledger, two turns: the second turn repeats a flagged claim (\(again.repeatedCount) repeated)")
print("  reviews \(stats.reviews), claims \(stats.claims), flagged \(stats.flagged), repeated \(stats.repeated)")
