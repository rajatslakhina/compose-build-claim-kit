/// The words that state each rule. A clause states a rule when the cue's topic is there, one of its phrases is there
/// in prose, and the clause holds no other negation than one just before the phrase (or, for a phrase that carries
/// its own, inside it), which turns the statement round.
struct RuleCue: Sendable {
    let rule: BuildRule
    let topic: @Sendable (Scan) -> Bool
    let phrases: [String]
    /// Words in the clause that make it state nothing for this cue.
    let excludes: [String]
    /// The phrases carry their own negation ("can't read"): only a negation before them turns them.
    var ownNegation = false
}

extension Scan {
    /// The clause speaks of `subject` and not of `rival`: in its own words, or, when it names neither, through its
    /// sentence.
    func about(_ subject: Topic, not rival: Topic) -> Bool {
        if topics.contains(subject) { return !topics.contains(rival) }
        if topics.contains(rival) { return false }
        return context.topics.contains(subject) && !context.topics.contains(rival)
    }

    func names(_ topic: Topic) -> Bool {
        context.topics.contains(topic) || topics.contains(topic)
    }

    /// Images and code come up in the clause, its sentence or the question ("I edited my Dockerfile ...").
    var aboutImages: Bool {
        names(.rebuild) || context.question.contains(.rebuild)
    }

    /// The clause names the topic itself, or has no subject of its own and leans on its sentence's.
    func owns(_ topic: Topic) -> Bool {
        topics.contains(topic) || leans && context.topics.contains(topic)
    }

    /// The clause starts with a pronoun or has no subject of its own.
    var leans: Bool {
        let starts = ["doesn't", "does", "don't", "can't", "cannot", "won't", "isn't", "also", "only", "just", "never",
                      "still", "it", "it's", "they", "that", "this", "which", "and", "then", "so"]
        return clause.prose.split(whereSeparator: \.isWhitespace).first.map { starts.contains(String($0)) } == true
    }
}

enum RuleCues {
    static let all: [RuleCue] = argsCues + environmentCues + declarationCues + upCues + restartCues + pathCues
        + copyCues + imageCues + noValueCues + dotenvCues + unknownKeyCues + missingImageCues + missingTargetCues
        + pullFirstCues + noTargetCues

    /// Words of neighbouring tools this kit leaves alone.
    static let foreign = ["kubernetes", "k8s", "kubectl", "helm", "podman", "buildah", "github actions",
                          "build-push-action", "xcode", "xcodebuild", "gradle", "swift build", "bazel", "npm run build",
                          "docker buildx bake", "bake file"]

    /// Phrases that say a value is there without saying when: they count only in a clause that names the one side
    /// (`side`) and not the other.
    static let generic = ["see them", "sees them", "see it", "sees it", "can read them", "can read it", "can use them",
                          "can use it", "gets them", "get them", "has them"]
    /// Words that make a generic phrase say the value is missing ("sees them empty").
    static let emptyWords = ["empty", "blank", "unset", "nothing", "undefined"]
    /// On the side where a value is missing, "empty" says it is missing ("a `RUN` step sees the values empty");
    /// "isn't empty" turns it round.
    static let emptyPhrases = ["empty", "blank", "unset"]

    // MARK: Build args at runtime

    /// A sentence that names the `ENV` instruction speaks of the route that does carry an arg into the container.
    static func argsTopic(_ scan: Scan) -> Bool {
        scan.about(.args, not: .environment) && (scan.names(.runtime) || scan.names(.buildTime))
            && !scan.names(.envInstruction) && !scan.topics.contains(.dotenv)
    }

    static let argsRuntimePhrases = [
        "become environment variables", "becomes an environment variable", "become env vars", "becomes an env var",
        "available at runtime", "available at run time", "available in the running container",
        "available to the running container", "available in the container", "available inside the container",
        "available to the container", "set in the container", "set inside the container",
        "set in the running container",
        "passed to the container", "passed into the container", "passed to the running container",
        "end up in the container", "end up in the running container", "ends up in the container",
        "persist into the container", "persist at runtime", "persist into the running container",
        "persist after the build", "persists after the build", "carry over to the container",
        "carry over into the container", "carry over to runtime", "carried over", "visible at runtime",
        "visible in the container", "visible to the container", "visible inside the container",
        "visible in the running container", "visible to the running container", "the container sees",
        "the running container sees", "the container can see", "the running container can see",
        "can read them at runtime", "can read it at runtime", "reach the container", "reach the running container",
        "reaches the running container", "reaches the container", "exported to the container", "in process.env",
        "in os.environ", "exports build args into", "exports them into", "exports it into",
        "into the running container"]
    static let argsBuildOnlyPhrases = [
        "only during the build", "only at build time", "only at build-time", "only while the image is built",
        "only while the image is being built", "only while building", "only exist during the build",
        "only exists during the build", "only exist at build time", "only exists at build time", "build-time only",
        "build time only", "only available during", "only available at build", "only available while",
        "only to the build", "only in the build", "only for the build", "reach only the build",
        "reaches only the build", "reach the build only", "reaches the build only", "only the build sees",
        "only the build can see",
        "gone at runtime", "gone once the image is built", "gone after the build", "disappear after the build",
        "disappears after the build", "discarded after the build", "build-only", "only used during the build",
        "only used at build time", "only used while building", "only affect the build", "only affects the build"]

    static let argsCues: [RuleCue] = [
        RuleCue(rule: .argsReachRuntime, topic: argsTopic, phrases: argsRuntimePhrases, excludes: foreign + emptyWords),
        RuleCue(rule: .argsReachRuntime, topic: argsRuntimeSide, phrases: generic, excludes: foreign + emptyWords),
        RuleCue(rule: .argsBuildOnly, topic: argsRuntimeSide, phrases: emptyPhrases, excludes: foreign),
        RuleCue(rule: .argsBuildOnly, topic: argsTopic, phrases: argsBuildOnlyPhrases, excludes: foreign)
    ]

    // MARK: environment: and env_file: at build time

    /// A clause about args that speaks of the running container and not of the build.
    static func argsRuntimeSide(_ scan: Scan) -> Bool {
        argsTopic(scan) && scan.topics.contains(.runtime) && !scan.topics.contains(.buildTime)
    }

    /// A clause about `environment:` that speaks of the build and not of the running container.
    static func environmentBuildSide(_ scan: Scan) -> Bool {
        environmentTopic(scan) && scan.topics.contains(.buildTime) && !scan.topics.contains(.runtime)
    }

    static func environmentTopic(_ scan: Scan) -> Bool {
        scan.about(.environment, not: .args) && scan.names(.buildTime) && !scan.topics.contains(.dotenv)
    }

    static let environmentBuildPhrases = [
        "to the build", "into the build", "available during the build", "available at build time",
        "available at build-time", "available while building", "available in the dockerfile",
        "available to the dockerfile", "available to the build", "available in run", "available to run",
        "visible during the build", "visible in run", "visible to run", "visible to the build", "the build sees",
        "the build can see", "can use them in run", "can use it in run", "use them in run", "use it in run",
        "used during the build", "before building", "before the build", "applies to the build", "apply to the build",
        "affect the build", "affects the build", "loaded into the build", "reach the build", "reaches the build",
        "passed to the build", "passes them to the build", "build can read", "exposes it to", "exposes them to",
        "exposed to run", "to run steps", "to the run steps", "to run instructions", "feeds run", "feed run"]
    static let environmentRuntimePhrases = [
        "only at runtime", "only at run time", "only when the container runs", "only when the container starts",
        "only to the running container", "only in the running container", "only for the running container",
        "only set when the container", "runtime only", "runtime-only", "only the running container",
        "only to the container", "only inside the container", "only in the container", "only apply to the container",
        "only applies to the container", "only apply to the running container", "only applies to the running container",
        "only affect the running container", "only affects the running container", "only affect the container",
        "only affects the container", "in the running container only", "at runtime only",
        "to the running container only", "only when it runs", "only once the container", "only for the container"]

    static let environmentCues: [RuleCue] = [
        RuleCue(rule: .environmentReachesBuild, topic: environmentTopic, phrases: environmentBuildPhrases,
                excludes: foreign + emptyWords),
        RuleCue(rule: .environmentReachesBuild, topic: environmentBuildSide, phrases: generic,
                excludes: foreign + emptyWords),
        RuleCue(rule: .environmentRuntimeOnly, topic: environmentBuildSide, phrases: emptyPhrases, excludes: foreign),
        RuleCue(rule: .environmentRuntimeOnly, topic: environmentTopic, phrases: environmentRuntimePhrases,
                excludes: foreign)
    ]

    // MARK: args: keys without ARG

    static func declarationTopic(_ scan: Scan) -> Bool {
        scan.about(.args, not: .environment) && scan.names(.declaration) && !scan.names(.proxy)
    }

    static let needsDeclarationPhrases = [
        "only reaches", "only reach", "only if the dockerfile declares", "only when the dockerfile declares",
        "only if you declare", "only when you declare", "only if it is declared", "only if declared", "must declare",
        "must be declared", "has to be declared", "have to be declared", "needs to be declared",
        "need to be declared", "has to declare", "have to declare", "need to declare", "needs to declare", "needs an",
        "need an", "needs a matching", "need a matching", "requires a matching", "require a matching", "requires an",
        "require an", "with a matching", "must have a matching", "must match an", "ignores it", "ignores them",
        "is ignored", "are ignored", "has no effect", "does nothing"]
    static let notConsumedPhrases = [
        "were not consumed", "not consumed", "isn't consumed", "aren't consumed", "never reaches", "never reach",
        "won't reach", "doesn't reach", "don't reach", "does not reach", "do not reach"]
    static let undeclaredPhrases = [
        "even without", "automatically available", "available automatically", "available without", "works without",
        "work without", "usable without", "visible without", "still reaches", "still reach", "still sees it",
        "still see it"]

    static let declarationCues: [RuleCue] = [
        RuleCue(rule: .argNeedsDeclaration, topic: declarationTopic, phrases: needsDeclarationPhrases,
                excludes: foreign),
        RuleCue(rule: .argNeedsDeclaration, topic: declarationTopic, phrases: notConsumedPhrases, excludes: foreign,
                ownNegation: true),
        RuleCue(rule: .undeclaredArgReachesBuild, topic: declarationTopic, phrases: undeclaredPhrases,
                excludes: foreign)
    ]
}
