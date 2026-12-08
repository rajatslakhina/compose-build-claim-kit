import Testing
@testable import ComposeBuildClaimKit

struct LedgerTests {
    @Test func repeatsAreMarked() async {
        let ledger = BuildLedger()
        let first = await ledger.review("`docker compose restart` rebuilds the image.", context: plainQuestion)
        #expect(first.verdict == .wrong)
        #expect(first.repeatedCount == 0)
        let second = await ledger.review("Again, `docker compose restart` rebuilds the image.", context: "Thanks!")
        #expect(second.repeatedCount == 1)
        let stats = await ledger.statistics
        #expect(stats.reviews == 2 && stats.flagged == 2 && stats.repeated == 1 && stats.claims == 2)
    }

    @Test func aTurnWithoutItsOwnMarkerKeepsOnlyRepeats() async {
        let ledger = BuildLedger()
        _ = await ledger.review("`docker compose restart` never builds.", context: plainQuestion)
        // No compose build word in this turn: a new mistake is not read against the earlier topic.
        let later = await ledger.review("Build args become environment variables in the running container.",
                                        context: "And in plain Docker?")
        #expect(later.findings.isEmpty)
    }

    @Test func forgetStartsOver() async {
        let ledger = BuildLedger()
        _ = await ledger.review("`docker compose restart` rebuilds the image.", context: plainQuestion)
        await ledger.forget()
        let again = await ledger.review("`docker compose restart` rebuilds the image.", context: plainQuestion)
        #expect(again.repeatedCount == 0)
    }

    @Test func fileFromAnEarlierTurnStillCounts() async {
        let ledger = BuildLedger()
        let compose = "Here:\n```yaml\n" + file("context: .") + "```\nIt's a docker compose build."
        _ = await ledger.review(compose, context: plainQuestion)
        let scene = checker.scene(for: "", context: "")
        #expect(scene.projects.isEmpty && !scene.aboutBuilding && !scene.answerShowsFile && !scene.ownMarker)
        let report = await ledger.review("With docker compose, `docker compose restart` rebuilds the image.")
        #expect(report.verdict == .wrong)
    }

    @Test func reportSummaries() {
        let report = checker.check("`docker compose restart` rebuilds the image.", context: plainQuestion)
        #expect(report.summary == "wrong: 1 claim(s), 1 wrong, 0 caution")
        #expect(report.corrections.count == 1)
        #expect(checker.check("Nothing here.").verdict == .noClaims)
        #expect(checker.check("`docker compose restart` never builds.", context: plainQuestion).verdict == .verified)
        #expect(checker.judge(BuildClaim(kind: .rule(.upReusesImage, affirmed: true), sentence: "")).severity
            == .holds)
        #expect(BuildFinding.Severity.holds < .wrong)
        let caution = checker.check("Docker compose build:\n```yaml\n" + file("context: .", "args:", "  - V") + "```\n"
                                    + "```dockerfile\nFROM alpine\n```")
        #expect(caution.verdict == .caution)
    }

    @Test func otherFencesAreNotCompose() {
        let manifest = "```yaml\napiVersion: v1\nservices:\n  web:\n    build:\n      contxt: .\n```"
        #expect(checker.check("docker compose build:\n" + manifest).findings.isEmpty)
    }
}
