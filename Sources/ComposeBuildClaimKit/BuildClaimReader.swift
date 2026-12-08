import Foundation

/// Reads what an answer says about building images with Docker Compose: general statements, and the problems of the
/// answer's own compose file and Dockerfile.
public struct BuildClaimReader: Sendable {
    public init() {}

    public func claims(in text: String, scene: BuildScene) -> [BuildClaim] {
        guard scene.aboutBuilding else { return [] }
        var claims = scene.answerProblems.map { BuildClaim(kind: .problem($0), sentence: "line \($0.line)") }
        for block in AnswerBlocks.split(text) where block.kind == .prose {
            var previous: SentenceContext?
            for sentence in Sentences.split(Self.readable(block.lines)) where !sentence.hasSuffix("?") {
                let (found, context) = self.claims(sentence: sentence, scene: scene, previous: previous)
                claims += found
                previous = context
            }
        }
        return claims
    }

    func claims(sentence: String, scene: BuildScene,
                previous: SentenceContext? = nil) -> ([BuildClaim], SentenceContext) {
        let text = Self.normalized(Self.unquoted(sentence))
        let context = SentenceContext(sentence: text, previous: previous, scene: scene)
        var kinds: [BuildClaim.Kind] = []
        for (raw, condition) in Self.clauses(text) {
            let scan = Scan(Clause(raw, condition: condition), context: context)
            kinds += rules(scan).map { .rule($0.rule, affirmed: $0.affirmed) }
        }
        var unique: [BuildClaim.Kind] = []
        for kind in kinds where !unique.contains(kind) { unique.append(kind) }
        return (unique.map { BuildClaim(kind: $0, sentence: sentence) }, context)
    }

    /// Negations that describe the setup, not the claim: "not just the build" contrasts, it does not deny. A rewrite
    /// uses only words the negation counter does not count.
    static let rewrites = [("not just", "beyond just"), ("not only", "beyond only"),
                           (" and doesn't ", ", and doesn't "), (" and does not ", ", and does not "),
                           (" and don't ", ", and they don't "), (" and isn't ", ", and isn't "),
                           (" and can't ", ", and can't "), (" and won't ", ", and won't "),
                           (" and never ", ", and it never "), (" and always ", ", and it always "),
                           (" and also ", ", and also "), ("no matter", "regardless of"),
                           (", not ", "; not "), (" rather than ", "; not "), (" instead of ", "; not "),
                           ("with nothing", "lacking anything"),
                           ("no value", "lacking a value"), ("no matching", "lacking a matching"),
                           ("no `=`", "lacking an equals"), ("no equals", "lacking an equals")]

    static func normalized(_ text: String) -> String {
        Sentences.pieces(text).map { piece in
            guard !piece.isCode else { return "`" + piece.text + "`" }
            return rewrites.reduce(piece.text) {
                $0.replacingOccurrences(of: $1.0, with: $1.1, options: .caseInsensitive)
            }
        }.joined()
    }

    struct Statement: Hashable {
        let rule: BuildRule
        let affirmed: Bool
    }

    /// The sentence's clauses, each with the leading condition it carries ("If `api` lists only `front`, it
    /// leaves `default`"), and a clause that is only code joined to the next.
    static func clauses(_ text: String) -> [(String, String?)] {
        var joined: [String] = []
        var pending: String?
        for clause in Sentences.clauses(text) {
            let lead = pending.map { $0 + ": " } ?? ""
            pending = nil
            if Sentences.prose(clause).allSatisfy({ $0 == "\u{2022}" || $0 == "*" || $0.isWhitespace }) {
                pending = lead + clause
            } else {
                joined.append(lead + clause)
            }
        }
        return (joined + (pending.map { [$0] } ?? [])).map(splitCondition)
    }

    static let conditionStarts = ["if ", "when ", "unless ", "once ", "as long as ", "in case ", "whenever ", "after ",
                                  "before ", "since ", "because "]

    /// "If a service lists only `front`, it leaves `default`": the condition, and the clause after its comma.
    static func splitCondition(_ clause: String) -> (String, String?) {
        let folded = clause.folded
        guard conditionStarts.contains(where: { folded.hasPrefix($0) }) else { return (clause, nil) }
        var inCode = false
        for index in clause.indices where clause[index] == "`" || clause[index] == "," {
            if clause[index] == "`" {
                inCode.toggle()
                continue
            }
            guard !inCode else { continue }
            let rest = clause[clause.index(after: index)...].trimmed
            return rest.isEmpty ? (clause, nil) : (rest, String(clause[..<index]))
        }
        return (clause, nil)
    }

    /// The rules a clause states. An instruction states nothing. A phrase that overlaps another cue's phrase which
    /// starts earlier gives way to it; two cues that still contradict each other state nothing.
    func rules(_ scan: Scan) -> [Statement] {
        // "To get a value into the build:" names a goal; it states nothing.
        guard !scan.clause.isInstruction, !scan.clause.prose.hasPrefix("to ") else { return [] }
        var found: [(statement: Statement, range: Range<String.Index>)] = []
        let condition = scan.clause.condition.map(Sentences.plain) ?? ""
        for cue in RuleCues.all
            where !Words.containsAny(scan.plain + " " + condition, cue.excludes) && cue.topic(scan) {
            guard let (phrase, words) = scan.match(cue.phrases), !scan.hypothetical(before: phrase) else { continue }
            guard let negated = scan.turned(at: phrase, words: words, own: cue.ownNegation) else { continue }
            let (rule, affirmed) = cue.rule.canonical(affirmed: !negated)
            let range = phrase..<scan.plain.index(phrase, offsetBy: words.count)
            found.append((Statement(rule: rule, affirmed: affirmed), range))
        }
        let kept = found.filter { item in
            !found.contains { other in
                other.range.overlaps(item.range) && other.range.lowerBound < item.range.lowerBound
            }
        }.map(\.statement) + [Self.precedence(scan)].compactMap(\.self)
        var unique: [Statement] = []
        for statement in kept where !unique.contains(statement) { unique.append(statement) }
        return unique.filter { !unique.contains(Statement(rule: $0.rule, affirmed: !$0.affirmed)) }
    }

    /// "`--build-arg V=2` overrides `args:`" or "the file's `args:` win over `--build-arg`": who wins is whoever is
    /// named last before the verb.
    static func precedence(_ scan: Scan) -> Statement? {
        guard scan.topics.contains(.buildArgFlag), !scan.clause.isInstruction,
              !Words.containsAny(scan.plain, RuleCues.foreign),
              let (verb, words) = scan.match(RuleCues.precedenceVerbs + RuleCues.losingVerbs),
              !scan.hypothetical(before: verb), var turned = scan.turned(at: verb, words: words) else { return nil }
        if RuleCues.losingVerbs.contains(words) { turned.toggle() }
        let before = String(scan.plain[..<verb])
        let last = { (phrases: [String]) in phrases.compactMap { before.range(of: $0, options: .backwards) }
            .map(\.lowerBound).max() }
        guard let flag = last(RuleCues.flagWords), last(RuleCues.fileWords).map({ $0 < flag }) ?? true else {
            guard last(RuleCues.fileWords) != nil else { return nil }
            return Statement(rule: .argsBeatBuildArgFlag, affirmed: !turned)
        }
        return Statement(rule: .argsBeatBuildArgFlag, affirmed: turned)
    }

    /// The lines that state something, list markers dropped. Headings, blockquotes (someone else's words) and
    /// table rows state nothing.
    static func readable(_ lines: [String]) -> [String] {
        lines.compactMap { line in
            let trimmed = line.trimmed
            if trimmed.isEmpty || trimmed.hasPrefix("#") || trimmed.hasPrefix(">") || trimmed.hasPrefix("|") {
                return nil
            }
            return withoutMarker(line)
        }
    }

    /// `- item`, `* item`, `1. item`: the item's text.
    static func withoutMarker(_ line: String) -> String {
        let trimmed = line.trimmed
        for marker in ["- ", "* ", "+ "] where trimmed.hasPrefix(marker) { return String(trimmed.dropFirst(2)) }
        if let dot = trimmed.firstIndex(of: "."), dot != trimmed.startIndex,
           trimmed[..<dot].allSatisfy(\.isNumber), trimmed[dot...].hasPrefix(". ") {
            return String(trimmed[trimmed.index(dot, offsetBy: 2)...])
        }
        return line
    }

    /// The sentence without quoted prose, code inside the quotes included: a claim in quotes is someone else's, and
    /// a quoted error message states nothing. A sentence whose quotes do not pair up is kept whole.
    static func unquoted(_ sentence: String) -> String {
        var text = ""
        var inQuote = false
        for piece in Sentences.pieces(sentence) {
            if piece.isCode {
                if !inQuote { text += "`" + piece.text + "`" }
                continue
            }
            let characters = Array(piece.text)
            for (index, character) in characters.enumerated() {
                if isQuote(characters, at: index) {
                    inQuote.toggle()
                } else if !inQuote {
                    text.append(character)
                }
            }
        }
        return inQuote ? sentence : text
    }

    /// A double or curly quote, or a straight single quote that opens after a space or closes before one; an
    /// apostrophe inside a word (`service's`) is neither.
    static func isQuote(_ characters: [Character], at index: Int) -> Bool {
        let character = characters[index]
        if "\"\u{201C}\u{201D}\u{2018}\u{2019}".contains(character) {
            return character != "\u{2019}" || !Words.isWord(index + 1 < characters.count ? characters[index + 1] : nil)
        }
        guard character == "'" else { return false }
        let before = index > 0 ? characters[index - 1] : nil
        let after = index + 1 < characters.count ? characters[index + 1] : nil
        return Words.isWord(before) != Words.isWord(after)
    }
}
