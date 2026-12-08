/// What the whole sentence speaks of, for a clause that leans on another one, and what the sentence before named
/// when this one points back to it ("They are gone at runtime").
struct SentenceContext: Sendable {
    /// The sentence, folded, without code marks.
    var plain = ""
    var topics: Set<Topic> = []
    /// The words of the sentence's code spans, generic keys dropped: what a later sentence can share to stay on the
    /// same subject.
    var codeWords: Set<String> = []
    /// What the question's prose speaks of.
    var question: Set<Topic> = []

    static let genericCodeWords: Set<String> = ["services", "service", "compose", "docker", "up", "yaml", "image",
                                                "build", "true", "false", "web", "app", "api", "run", "args"]

    static func words(of codes: [String]) -> Set<String> {
        Set(codes.flatMap { code in
            code.lowercased().split { !($0.isLetter || $0.isNumber || $0 == "_" || $0 == "-" || $0 == ".") }
                .map(String.init)
        }).subtracting(genericCodeWords)
    }

    /// Pronouns that point back to what the sentence before named.
    static let backReferences = ["it ", "it's ", "that ", "this ", "they ", "those ", "these ", "such ", "then ",
                                 "the value ", "the values ", "the variable ", "the variables "]

    init(sentence: String = "", previous: SentenceContext? = nil, scene: BuildScene = BuildScene()) {
        plain = Sentences.plain(sentence)
        topics = Topics.of(sentence)
        question = scene.questionTopics
        codeWords = Self.words(of: Sentences.codeSpans(sentence))
        if let previous, Self.backReferences.contains(where: { plain.hasPrefix($0) })
            || !codeWords.isDisjoint(with: previous.codeWords) {
            topics.formUnion(previous.topics)
        }
        if topics.isDisjoint(with: Topic.subjects) {
            topics.formUnion(scene.questionTopics)
        }
        topics.formUnion(scene.carried)
    }
}
