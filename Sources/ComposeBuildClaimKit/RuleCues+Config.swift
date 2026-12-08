extension RuleCues {
    // MARK: Unknown keys under build:

    static func unknownKeyTopic(_ scan: Scan) -> Bool {
        scan.names(.unknownKey) && (scan.names(.buildKey) || Words.contains(scan.context.plain, "build"))
    }

    static let keyIgnoredPhrases = [
        "is accepted", "are accepted", "silently ignored", "is ignored", "are ignored", "just ignored", "gets ignored",
        "get ignored", "ignores it", "ignores them", "is allowed", "are allowed", "passes validation", "is valid",
        "are valid", "has no effect", "is harmless"]
    static let notCheckedPhrases = [
        "aren't checked", "isn't checked", "not checked", "aren't validated", "isn't validated", "not validated",
        "never checked", "never validated"]
    static let keyRefusedPhrases = [
        "refuses", "rejects", "refused", "rejected", "fails validation", "errors out", "additional property",
        "is an error", "stops with", "complains"]
    static let notAllowedPhrases = ["is not allowed", "isn't allowed", "aren't allowed", "are not allowed",
                                    "not allowed"]

    /// The clause names a key that really is unknown under `build:`, or speaks of typos and unknown keys.
    /// A key `build:` does not take, with "under `build:`" in the same clause: "`environment:` is allowed on the
    /// service, not under `build:`" puts the place in another clause and is right.
    static func namesUnknownKey(_ scan: Scan) -> Bool {
        let keys = scan.codes.map { $0.code.trimmed }.filter { $0.hasSuffix(":") }.map { String($0.dropLast()) }
        let underBuild = Words.containsAny(scan.plain, ["under build:", "under build", "inside build:",
                                                        "in the build section", "under the build section",
                                                        "nested under build", "under the build key"])
        return Words.containsAny(scan.plain, ["typo", "unknown", "misspelled", "misspelling", "additional property",
                                              "isn't a build key", "not a build key"])
            || underBuild && keys.contains { !BuildProject.buildKeys.contains($0) && $0 != "build"
                && !$0.hasPrefix("x-") }
    }

    static let unknownKeyCues: [RuleCue] = [
        RuleCue(rule: .unknownBuildKeyIgnored, topic: { unknownKeyTopic($0) && namesUnknownKey($0) },
                phrases: keyIgnoredPhrases, excludes: foreign),
        RuleCue(rule: .unknownBuildKeyIgnored, topic: { unknownKeyTopic($0) && namesUnknownKey($0) },
                phrases: notCheckedPhrases, excludes: foreign, ownNegation: true),
        RuleCue(rule: .unknownBuildKeyRefused, topic: unknownKeyTopic, phrases: keyRefusedPhrases, excludes: foreign),
        RuleCue(rule: .unknownBuildKeyRefused, topic: unknownKeyTopic, phrases: notAllowedPhrases, excludes: foreign,
                ownNegation: true)
    ]

    // MARK: docker compose up and a missing image

    /// "Missing" said of the image itself: "if the `build:` section is missing" is another case.
    static let imageMissing = ["image does not exist", "image doesn't exist", "image is missing", "missing image",
                               "image isn't there", "image is not there", "no image yet", "image hasn't been built",
                               "image has not been built", "not built yet", "first time", "first run", "after cloning",
                               "fresh clone", "image isn't built", "image does not exist yet", "nonexistent image"]

    static func missingImageTopic(_ scan: Scan) -> Bool {
        scan.owns(.up) && !scan.names(.target)
            && Words.containsAny(scan.context.plain + " " + (scan.clause.condition ?? "").folded, imageMissing)
            && !(scan.context.topics.contains(.imageKey) && !scan.context.topics.contains(.buildKey))
    }

    static let buildsMissingPhrases = [
        "builds it", "builds the image", "builds them", "builds a missing", "builds any missing", "builds missing",
        "builds it first", "build it", "build the image", "build a missing", "build missing", "build any missing",
        "builds the missing", "build the missing", "builds images that", "build images that"]

    static let missingImageCues: [RuleCue] = [
        RuleCue(rule: .upBuildsMissingImage, topic: missingImageTopic, phrases: buildsMissingPhrases,
                excludes: foreign + ["pull_policy", "--no-build", "pulls it", "pull it", "pulls the image"])
    ]

    // MARK: target: naming no stage

    /// A stage that does not exist, never `target:` itself left out ("when `target:` is missing ... last stage").
    static let stageMissing = ["stage that doesn't exist", "stage that does not exist", "stage doesn't exist",
                               "stage does not exist", "missing stage", "stage is missing", "no such stage",
                               "names no stage", "nonexistent stage", "non-existent stage", "unknown stage",
                               "stage that isn't there", "typo", "misspelled", "wrong name", "wrong stage"]

    static func missingTargetTopic(_ scan: Scan) -> Bool {
        scan.names(.target) && Words.containsAny(scan.context.plain + " " + (scan.clause.condition ?? "").folded,
                                                 stageMissing)
    }

    static let fallsBackPhrases = [
        "falls back", "fall back", "uses the last stage", "builds the last stage", "builds the whole",
        "builds the final stage", "uses the final stage", "is ignored", "ignores it", "silently", "quietly"]
    static let stopsPhrases = [
        "fails", "fail", "stops", "errors", "error", "could not be found", "aborts", "breaks", "refuses"]

    static let missingTargetCues: [RuleCue] = [
        RuleCue(rule: .missingTargetFallsBack, topic: missingTargetTopic, phrases: fallsBackPhrases, excludes: foreign),
        RuleCue(rule: .missingTargetStopsBuild, topic: missingTargetTopic, phrases: stopsPhrases, excludes: foreign)
    ]
}

extension RuleCues {
    // MARK: image: and build: with the image missing

    static func pullFirstTopic(_ scan: Scan) -> Bool {
        let bothInSentence = scan.context.topics.contains(.imageKey) && scan.context.topics.contains(.buildKey)
        return (scan.names(.imageAndBuild) || bothInSentence)
            && Words.containsAny(scan.plain, ["pull", "pulls", "pulling", "registry"])
    }

    static let skipsPullPhrases = ["without trying to pull", "without pulling", "skips the pull", "skipping the pull",
                                   "without a pull", "straight to the build", "goes straight to building"]
    static let pullsFirstPhrases = ["tries to pull", "pulls it first", "attempts to pull", "tries pulling",
                                    "pull it first", "pulls first", "pull first", "trying to pull",
                                    "pulls the image first",
                                    "attempting to pull", "tries a pull", "try to pull"]

    static let pullFirstCues: [RuleCue] = [
        RuleCue(rule: .missingImageNeverPulled, topic: pullFirstTopic, phrases: skipsPullPhrases,
                excludes: foreign + ["pull_policy"]),
        RuleCue(rule: .missingImagePulledFirst, topic: pullFirstTopic, phrases: pullsFirstPhrases,
                excludes: foreign + ["pull_policy"])
    ]

    // MARK: No target:

    static let firstStagePhrases = ["the first stage", "first stage", "the earliest stage", "the top stage"]
    static let lastStagePhrases = ["the last stage", "last stage", "the final stage", "final stage", "the last one",
                                   "the bottom stage"]

    static let noTargetCues: [RuleCue] = [
        RuleCue(rule: .noTargetFirstStage, topic: { $0.names(.noTarget) }, phrases: firstStagePhrases,
                excludes: foreign),
        RuleCue(rule: .noTargetLastStage, topic: { $0.names(.noTarget) }, phrases: lastStagePhrases, excludes: foreign)
    ]
}
