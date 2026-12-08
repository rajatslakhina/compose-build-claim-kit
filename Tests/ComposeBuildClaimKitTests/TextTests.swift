@testable import ComposeBuildClaimKit
import Testing

@Suite("Text helpers")
struct TextTests {
    @Test func words() {
        #expect(Words.contains("it runs, run it", "run"))
        #expect(!Words.contains("rerun", "run"))
        #expect(Words.contains("a `&&` b", "`&&`"))
        #expect(!Words.isWord(nil))
    }

    @Test func blocksAndSentences() {
        let blocks = AnswerBlocks.split("Intro.\n```yaml\na: 1\n```\nMiddle.\n~~~\nopen")
        #expect(blocks.count == 4)
        #expect(blocks[1].kind == .code(info: "yaml") && blocks[1].text == "a: 1")
        #expect(Sentences.split(["It runs `app.js`. Then e.g. this! Done?", "", "Last"])
            == ["It runs `app.js`.", "Then e.g. this!", "Done?", "Last"])
        #expect(Sentences.codeSpans("a `b` c `d`") == ["b", "d"])
        #expect(Sentences.clauses("`a; b` runs, but `c` is fine; d") == ["`a; b` runs", "`c` is fine", "d"])
        #expect(Sentences.negationCount("it doesn't and won't, not never") == 4)
    }

    @Test func clauses() {
        let clause = Clause("Note that also `$$HOME` is set")
        #expect(clause.text == "`$$HOME` is set")
        #expect(Clause("Use `sh -c`").isInstruction)
        #expect(!Clause("It runs").isInstruction)
        #expect(Clause("If it fails, use `x`").isInstruction)
        #expect(!Clause("If it fails, compose stops").isInstruction)
        #expect(Clause("x", condition: "if y").condition == "if y")
    }

    @Test func quotesAndAsides() {
        #expect(BuildClaimReader.unquoted("It says \"`a` waits\" here") == "It says  here")
        #expect(BuildClaimReader.unquoted("It's \"open") == "It's \"open")
        #expect(BuildClaimReader.unquoted("the services\u{2019}") == "the services\u{2019}")
        #expect(BuildClaimReader.unquoted("it\u{2019}s fine") == "it\u{2019}s fine")
        #expect(BuildClaimReader.unquoted("say 'hi'") == "say ")
        #expect(BuildClaimReader.withoutMarker("1. Compose stops it") == "Compose stops it")
        #expect(BuildClaimReader.withoutMarker("- item") == "item")
        #expect(BuildClaimReader.withoutMarker("1.5 GB") == "1.5 GB")
        #expect(BuildClaimReader.withoutMarker("plain") == "plain")
        #expect(BuildClaimReader.readable(["# Head", "> quote", "| a | b |", "", "- item", "text"]) == ["item", "text"])
    }

    @Test func conditionsAndJoinedCode() {
        let parts = BuildClaimReader.clauses("If it ignores `SIGTERM`, `docker stop` waits 10 seconds")
        #expect(parts.count == 1 && parts[0].0 == "`docker stop` waits 10 seconds")
        #expect(parts[0].1 == "If it ignores `SIGTERM`")
        #expect(BuildClaimReader.splitCondition("If `a, b` holds").1 == nil)
        #expect(BuildClaimReader.splitCondition("If it holds,").1 == nil)
        #expect(BuildClaimReader.splitCondition("It holds, then").1 == nil)
        #expect(BuildClaimReader.clauses("It reads: `SIGINT`").map(\.0) == ["It reads", "`SIGINT`"])
        #expect(BuildClaimReader.clauses("`SIGKILL`: no grace").map(\.0) == ["`SIGKILL`: no grace"])
    }
}
