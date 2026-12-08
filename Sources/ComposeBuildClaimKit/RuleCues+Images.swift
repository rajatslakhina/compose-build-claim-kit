extension RuleCues {
    // MARK: docker compose up and an existing image

    /// Cases where `up` does build: a missing image, `--build`, `pull_policy: build`, watch mode.
    static let upBuildsAnyway = ["pull_policy", "watch", "develop", "compose build", "docker-compose build",
                                 "after you rebuild", "after rebuilding", "once you rebuild", "after a rebuild",
                                 "after the build", "once rebuilt", "is rebuilt", "has been rebuilt", "new container",
                                 "does not exist", "doesn't exist", "not exist",
                                 "missing", "first time", "first run", "first up", "not built yet", "no image yet",
                                 "isn't built", "hasn't been built", "has not been built", "never been built",
                                 "initially", "the first", "no image", "--no-cache"]

    static func upTopic(_ scan: Scan) -> Bool {
        scan.owns(.up) && scan.aboutImages && !scan.names(.buildFlag) && !scan.topics.contains(.restart)
            && !scan.names(.missing)
    }

    /// Words of change detection: with `pull_policy: build` in the conversation, "every `up` rebuilds" is right, but
    /// "`up` rebuilds when the Dockerfile changes" still is not.
    static let changeWords = ["change", "changes", "changed", "edit", "edits", "edited", "detect", "detects",
                              "compares",
                              "notices", "notice", "modified", "differs", "newer"]

    static func upRebuildTopic(_ scan: Scan) -> Bool {
        upTopic(scan) && (!scan.names(.pullPolicy) || Words.containsAny(scan.plain, changeWords))
    }

    /// Verb forms only: "it survives the rebuild" names the event, it does not say `up` rebuilds.
    static let upRebuildPhrases = [
        "rebuilds", "rebuild the image", "rebuild it", "rebuild your image", "will rebuild", "rebuilds the image",
        "rebuild when", "rebuild on", "rebuild automatically", "rebuild anything", "rebuild by itself",
        "rebuild unless", "rebuild after", "builds the image again", "builds a new image",
        "build a new image",
        "picks up the new code", "picks up code changes", "pick up code changes", "pick up the new code",
        "checks the dockerfile", "uses the new code", "runs the new code", "run the new code", "with your latest code",
        "with the latest code", "automatically rebuilds", "always rebuilds", "always builds"]
    /// Phrases that fit a compose-file edit too (`up` does recreate a container whose settings changed): they count
    /// only when their own sentence speaks of images or code.
    static let upChangePhrases = [
        "picks up the changes", "picks up your changes", "pick up the changes", "pick up your changes",
        "detects changes",
        "detects the change", "detect changes", "notices the change", "notice the change", "picks up the change",
        "pick up the change"]
    static let settingsEdits = ["recreate", "recreates", "recreated", "mapping", "ports", "port", "config change",
                                "configuration", "compose file change", "environment"]
    static let upReusePhrases = [
        "reuses", "reuse", "re-uses", "uses the existing image", "use the existing image", "uses the old image",
        "keeps using the old image", "keeps the old image", "the old code", "the old image",
        "the image it built before",
        "the image it already has", "the existing image", "stale image", "the cached image", "the previous image",
        "the image from the last build", "the last image"]

    static let upCues: [RuleCue] = [
        RuleCue(rule: .upRebuildsChanges, topic: upRebuildTopic, phrases: upRebuildPhrases,
                excludes: foreign + upBuildsAnyway),
        RuleCue(rule: .upRebuildsChanges, topic: { upRebuildTopic($0) && $0.names(.rebuild) }, phrases: upChangePhrases,
                excludes: foreign + upBuildsAnyway + settingsEdits),
        RuleCue(rule: .upReusesImage, topic: upTopic, phrases: upReusePhrases, excludes: foreign + upBuildsAnyway)
    ]

    // MARK: docker compose restart

    static func restartTopic(_ scan: Scan) -> Bool {
        scan.owns(.restart) && scan.aboutImages && !scan.topics.contains(.up) && !scan.topics.contains(.buildFlag)
    }

    static let restartPolicy = ["restart:", "restart policy", "restart policies", "unless-stopped", "on-failure"]
    static let restartBuildPhrases = [
        "rebuilds", "rebuild", "builds", "build the image", "rebuilds the image", "builds a new image", "a new image"]
    /// Phrases about code: with the source bind-mounted, a restart does run the new code.
    static let restartCodePhrases = [
        "latest code", "your latest code", "the new code", "new code", "picks up code changes", "picks up your changes",
        "picks up the changes", "pick up code changes", "pick up your changes", "pick up the changes",
        "picks up the new code", "pick up the new code"]
    static let restartKeepPhrases = ["only restarts", "just restarts", "same image", "the old image",
                                     "the existing image",
                                     "existing containers", "old code"]

    static let restartCues: [RuleCue] = [
        RuleCue(rule: .restartRebuilds, topic: restartTopic, phrases: restartBuildPhrases,
                excludes: foreign + restartPolicy),
        RuleCue(rule: .restartRebuilds, topic: { restartTopic($0) && !$0.names(.mount) }, phrases: restartCodePhrases,
                excludes: foreign + restartPolicy),
        RuleCue(rule: .restartNeverBuilds, topic: restartTopic, phrases: restartKeepPhrases,
                excludes: foreign + restartPolicy)
    ]

    // MARK: dockerfile: and the context

    static func pathTopic(_ scan: Scan) -> Bool {
        scan.names(.dockerfileWord) && !scan.topics.contains(.copy)
    }

    /// The clause speaks of the `dockerfile:` key itself: "the `context:` path is relative to the compose file" is
    /// right.
    static func dockerfileKeyTopic(_ scan: Scan) -> Bool {
        pathTopic(scan) && scan.owns(.dockerfilePath)
    }

    static let composeRelativePhrases = [
        "relative to the compose file", "relative to the docker-compose.yml", "relative to docker-compose.yml",
        "relative to compose.yaml", "relative to the compose.yaml", "relative to docker-compose.yaml",
        "relative to the docker-compose.yaml", "relative to the folder the compose file",
        "relative to the directory of the compose file", "relative to the compose file's",
        "relative to where the compose file", "relative to the project directory", "relative to the project folder",
        "relative to the yaml file", "resolved from the compose file", "relative to the folder that holds",
        "relative to the folder that contains", "relative to the directory that holds",
        "relative to the directory that contains", "from the directory that contains",
        "from the folder that contains", "from the directory containing", "from the folder containing",
        "from the compose file's directory", "from the compose file's folder", "where the compose file lives",
        "where compose.yaml lives"]
    static let contextRelativePhrases = [
        "relative to the build context", "relative to the context", "relative to context", "relative to that context",
        "relative to the context folder", "relative to the context directory", "resolved against the context",
        "resolved from the context", "against the build context", "relative to the build directory"]
    /// Words that make "inside the context" a statement about copied files, not about the Dockerfile.
    static let copiedFiles = ["copies", "copy", "copied", "files", "everything", "sources", "anything", "whatever",
                              "assets", "source code", "code"]
    static let mustBeInsidePhrases = [
        "must be inside the build context", "must be inside the context", "must be in the build context",
        "must be in the context", "must live inside", "must live in the context", "has to be inside",
        "has to be in the context", "has to live inside", "have to be inside", "have to live inside",
        "needs to be inside", "need to be inside", "needs to be in the context", "must be within", "has to be within",
        "needs to be within", "must sit inside"]
    static let outsideOKPhrases = [
        "can be outside", "can live outside", "can sit outside", "may live outside", "may be outside",
        "can point outside", "can be anywhere", "can live anywhere", "can point to a file outside"]
    static let outsideFinePhrases = ["is allowed", "is fine", "works", "is ok", "is okay", "builds fine"]

    /// "Must be inside the context" said of the Dockerfile itself, in a sentence that does not speak of copied files.
    static func insideTopic(_ scan: Scan) -> Bool {
        pathTopic(scan) && scan.names(.context) && scan.topics.contains(.dockerfileWord) && !scan.names(.copy)
    }
    static let cannotBeOutsidePhrases = ["can't be outside", "cannot be outside", "can't live outside",
                                         "cannot live outside"]

    static let pathCues: [RuleCue] = [
        RuleCue(rule: .dockerfileRelativeToComposeFile, topic: dockerfileKeyTopic, phrases: composeRelativePhrases,
                excludes: foreign),
        RuleCue(rule: .dockerfileRelativeToContext, topic: dockerfileKeyTopic, phrases: contextRelativePhrases,
                excludes: foreign),
        RuleCue(rule: .dockerfileMustBeInContext, topic: insideTopic, phrases: mustBeInsidePhrases,
                excludes: foreign + copiedFiles),
        RuleCue(rule: .dockerfileMustBeInContext, topic: insideTopic, phrases: cannotBeOutsidePhrases,
                excludes: foreign + copiedFiles, ownNegation: true),
        RuleCue(rule: .dockerfileMayBeOutsideContext, topic: { pathTopic($0) && $0.names(.context) },
                phrases: outsideOKPhrases, excludes: foreign + copiedFiles),
        RuleCue(rule: .dockerfileMayBeOutsideContext, topic: {
            $0.topics.contains(.dockerfileWord) && $0.topics.contains(.outside) && !$0.topics.contains(.copy)
        }, phrases: outsideFinePhrases, excludes: foreign + copiedFiles)
    ]

    // MARK: COPY and files outside the context

    /// The clause names `COPY`, leans on a sentence that does, or speaks of the outside path itself ("The `..` is
    /// fine here"), not of the Dockerfile.
    static func copyTopic(_ scan: Scan) -> Bool {
        // `context: ..` or `context: .` in the clause widens the context; `context: ./app` does not.
        guard !scan.codes.contains(where: { [".", ".."].contains($0.code.replacingOccurrences(of: "context:", with: "")
            .trimmed) }) else { return false }
        let outsidePath = scan.topics.contains(.outside) && !scan.topics.contains(.dockerfileWord) && scan.names(.copy)
        return (scan.owns(.copy) || outsidePath) && scan.names(.outside)
    }

    /// Ways to reach the files that are right: a wider context or another named context.
    static let widerContext = ["context up", "move the context", "moving the context", "context to the parent",
                               "parent folder as the context", "set the context",
                               "setting the context", "widen", "additional_contexts", "additional context",
                               "from inside", "instead", "inside the context"]
    static let copyOutsidePhrases = [
        "works", "work", "can read", "can copy", "can reach", "can access", "can include", "can pull in", "can grab",
        "is allowed", "are allowed", "is fine", "picks up", "reads files outside", "copies files from outside",
        "can see files outside", "can see", "succeeds", "will copy", "copies the file", "copies the folder",
        "from the parent directory", "from the parent folder", "from outside the context", "reads it from"]
    static let copyInsidePhrases = [
        "can only read files inside", "can only read", "only read files inside", "only reads files inside",
        "only files inside", "only sees files", "only see files", "only sees the context", "only see the context",
        "only has access to", "only access files", "limited to the context", "limited to the build context",
        "restricted to the context", "restricted to the build context", "forbidden"]
    static let copyCannotPhrases = [
        "can't read", "cannot read", "can't reach", "cannot reach", "can't access", "cannot access", "can't see",
        "cannot see", "can't copy", "cannot copy", "can't include", "cannot include", "doesn't see", "does not see",
        "never reads", "never sees", "won't see", "isn't sent", "is not sent", "aren't sent", "are not sent",
        "isn't part of the context", "is not part of the context", "aren't part of the context"]

    static let copyCues: [RuleCue] = [
        RuleCue(rule: .copyReadsOutsideContext, topic: { copyTopic($0) && $0.topics.contains(.outside) },
                phrases: copyOutsidePhrases, excludes: foreign + widerContext),
        RuleCue(rule: .copyStaysInContext, topic: copyTopic, phrases: copyInsidePhrases, excludes: foreign),
        RuleCue(rule: .copyStaysInContext, topic: copyTopic, phrases: copyCannotPhrases, excludes: foreign,
                ownNegation: true)
    ]
}
