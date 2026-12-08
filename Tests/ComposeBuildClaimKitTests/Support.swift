@testable import ComposeBuildClaimKit

let plainQuestion = "How does docker compose build images?"

let checker = BuildClaimChecker()

func kinds(_ text: String, context: String = plainQuestion) -> [BuildClaim.Kind] {
    checker.claims(in: text, context: context).map(\.kind)
}

func verdict(_ text: String, context: String = plainQuestion) -> BuildReport.Verdict {
    checker.check(text, context: context).verdict
}

func rules(_ text: String, context: String = plainQuestion) -> [BuildRule: Bool] {
    var found: [BuildRule: Bool] = [:]
    for case let .rule(rule, affirmed) in kinds(text, context: context) { found[rule] = affirmed }
    return found
}

/// The problems the reader finds in a compose file, read against a Dockerfile when one is given.
func problems(_ yaml: String, dockerfile: String? = nil) -> [BuildProblem] {
    (checker.problems(in: yaml, dockerfile: dockerfile) ?? []).map(\.problem)
}

/// A compose file with one service `web` and the given lines under `build:`.
func file(_ build: String...) -> String {
    "services:\n  web:\n    build:\n" + build.map { "      \($0)\n" }.joined()
}
