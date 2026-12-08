extension RuleCues {
    // MARK: image: with build:

    static func imageTopic(_ scan: Scan) -> Bool {
        scan.names(.imageKey) && scan.names(.buildKey)
    }

    /// Statements about a service without `image:`, where the default name is right.
    static let withoutImage = ["without image", "without an image", "without the image", "no image", "omit", "omitting",
                               "leave out", "leaving out", "if you don't set", "if you do not set", "default name"]
    static let imageIgnoredPhrases = [
        "ignores image", "ignores the image", "image is ignored", "image: is ignored", "is ignored", "has no effect",
        "always named after the project", "named after the project and service", "always named after",
        "overrides image", "takes over"]
    static let imageNamesPhrases = [
        "tags it", "tags the image", "tags the built image", "tags the result", "names the built image",
        "names the image", "uses that name", "uses it as the name", "as the name of the built image", "as the tag",
        "gets that name", "is tagged", "tagged with", "tagged as", "name for the built image",
        "name of the built image", "names the result", "gets tagged"]

    static let imageCues: [RuleCue] = [
        RuleCue(rule: .imageIgnoredWithBuild, topic: imageTopic, phrases: imageIgnoredPhrases,
                excludes: foreign + withoutImage),
        RuleCue(rule: .imageNamesBuild, topic: imageTopic, phrases: imageNamesPhrases, excludes: foreign + withoutImage)
    ]

    // MARK: args: entries without a value

    static func noValueTopic(_ scan: Scan) -> Bool {
        scan.names(.noValue) && scan.names(.args) && !scan.topics.contains(.buildArgFlag)
    }

    /// What Compose does with the entry, never the outcome in `RUN`: with no `ARG` default the value is empty there.
    static let emptyArgPhrases = [
        "passed as an empty string", "passed empty", "set to an empty", "sets it to empty", "sends the arg as an empty",
        "sent as empty", "passes an empty", "set to empty", "is set to \"\"", "sent as an empty"]
    static let fromEnvironmentPhrases = [
        "from your shell", "from the shell", "from your environment", "from the environment",
        "from the host environment", "from the shell environment", "from the host's environment", "from .env",
        "from the .env file", "from your .env", "takes the value from", "reads the value from", "pulls the value from",
        "inherits", "picks up the value", "picks the value up", "uses the value from"]

    /// Verbs that say what Compose does with the entry, not what `RUN` ends up with.
    static let passingVerbs = ["pass", "passes", "passed", "send", "sends", "sent", "forwards", "hands"]

    static let noValueCues: [RuleCue] = [
        RuleCue(rule: .emptyArgWithoutValue, topic: noValueTopic, phrases: emptyArgPhrases, excludes: foreign),
        RuleCue(rule: .emptyArgWithoutValue, topic: { noValueTopic($0) && Words.containsAny($0.plain, passingVerbs) },
                phrases: ["as an empty string", "as empty"], excludes: foreign),
        RuleCue(rule: .argWithoutValueFromEnvironment, topic: noValueTopic, phrases: fromEnvironmentPhrases,
                excludes: foreign)
    ]

    // MARK: .env and the build

    static func dotenvTopic(_ scan: Scan) -> Bool {
        scan.names(.dotenv) && (scan.names(.buildTime) || scan.names(.args) || scan.names(.declaration))
            && !scan.topics.contains(.environment) && !scan.topics.contains(.noValue)
    }

    static let dotenvBuildPhrases = [
        "available in the dockerfile", "available during the build", "available at build time", "passed into the build",
        "passed to the build", "the build sees", "available as build args", "automatically available",
        "automatically passed", "visible in the dockerfile", "visible during the build", "the dockerfile can use",
        "can use them in run", "reach the build", "reaches the build", "loaded into the build",
        "available to the build",
        "available in run", "visible to the build", "into the build", "to the build", "forwards"]
    static let interpolationPhrases = [
        "through interpolation", "only through interpolation", "via interpolation", "only via", "for interpolation",
        "for variable substitution", "only for substitution", "only through", "only by interpolating",
        "by referencing it", "through variable substitution", "via variable substitution", "only when you reference",
        "only if you reference", "only when referenced", "only if referenced"]

    /// Words of interpolation: through `${VAR}`, a `.env` value does reach the build.
    static let interpolationWords = ["interpolation", "interpolate", "interpolates", "interpolated", "interpolating",
                                     "substitute", "substitutes", "substituted", "substitution", "${"]

    static let dotenvCues: [RuleCue] = [
        RuleCue(rule: .dotenvReachesBuild, topic: {
            dotenvTopic($0) && !Words.containsAny($0.context.plain, interpolationWords)
        }, phrases: dotenvBuildPhrases, excludes: foreign + emptyWords),
        RuleCue(rule: .dotenvOnlyThroughInterpolation, topic: dotenvTopic, phrases: interpolationPhrases,
                excludes: foreign)
    ]

    // MARK: The --build-arg flag against args:

    static let precedenceVerbs = ["overrides", "override", "wins over", "win over", "takes precedence over",
                                  "take precedence over", "beats", "beat", "always win", "always wins", "replaces",
                                  "replace", "trumps", "wins", "win", "takes precedence", "take precedence"]
    /// Verbs that say the subject loses ("`--build-arg` is ignored").
    static let losingVerbs = ["is ignored", "are ignored", "gets ignored", "get ignored", "has no effect",
                              "have no effect", "loses", "lose"]
    static let flagWords = ["--build-arg", "command line", "command-line", "cli", "flag"]
    static let fileWords = ["args:", "args", "compose file", "the file", "file's", "yaml", "compose.yaml",
                            "docker-compose.yml"]
}
