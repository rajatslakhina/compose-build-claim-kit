/// The sentences the kit writes for a flagged claim.
enum Wording {
    static func correction(_ kind: BuildClaim.Kind) -> String {
        switch kind {
        case let .rule(rule, _): rule.correction
        case let .problem(finding): problem(finding)
        }
    }

    static func problem(_ finding: BuildProblemFinding) -> String {
        let place = "`build:` of `\(finding.subject)` (line \(finding.line))"
        return switch finding.problem {
        case .unknownBuildKey:
            "\(place) has `\(finding.detail):`, which `build:` does not take; compose refuses the file (\"Additional "
                + "property \(finding.detail) is not allowed\")."
                + (["image", "environment", "env_file", "pull_policy", "volumes", "command"].contains(finding.detail)
                    ? " It belongs on the service, not under `build:`." : "")
        case .argsNotMapping:
            "`args:` in \(place) must be a list (`- NAME=value`) or a mapping (`NAME: value`) of plain values; compose "
                + "refuses it."
        case .wrongType:
            finding.detail == "build"
                ? "\(place) is a list; it must be a path or a mapping, and compose refuses it."
                : "`cache_from:` in \(place) must be a list; compose refuses one string."
        case .dockerfileAndInline:
            "\(place) sets both `dockerfile:` and `dockerfile_inline:`; compose refuses them together."
        case .argNotDeclared:
            "`\(finding.detail)` is under `args:` in \(place), but the Dockerfile never declares `ARG "
                + "\(finding.detail)`, so no `RUN` step sees it; add the `ARG` line after `FROM`."
        case .runtimeValueInBuild:
            "A `RUN` step reads `$\(finding.detail)`, which `\(finding.subject)` sets only under `environment:`; "
                + "unless the base image sets it, the build sees it empty. Pass it under `build: args:` and declare "
                + "`ARG \(finding.detail)`."
        case .targetNotFound:
            "`target: \(finding.detail)` in \(place) names no stage of the Dockerfile, so the build stops (\"target "
                + "stage \"\(finding.detail)\" could not be found\")."
        }
    }
}

extension BuildRule {
    /// What holds instead, for the not-holding rule of each pair.
    var correction: String {
        switch canonical(affirmed: true).0 {
        case .argsReachRuntime:
            "Values under `build: args:` reach only the build; the running container does not see them unless the "
                + "Dockerfile copies one into an `ENV` (`ENV NAME=$NAME`) or the service sets it under `environment:`."
        case .environmentReachesBuild:
            "`environment:` and `env_file:` reach only the running container; a `RUN` step during the build sees "
                + "them empty. Use `build: args:` with a matching `ARG` for build-time values."
        case .undeclaredArgReachesBuild:
            "A key under `args:` reaches `RUN` steps only if the Dockerfile declares it with `ARG NAME` (the proxy "
                + "args such as `HTTP_PROXY` excepted)."
        case .upRebuildsChanges:
            "`docker compose up` reuses the image it already has, so edits to the Dockerfile or copied code are not "
                + "picked up; run `docker compose up --build` (or `docker compose build` first)."
        case .restartRebuilds:
            "`docker compose restart` never builds: it restarts the existing containers with the old image; use "
                + "`docker compose up -d --build`."
        case .dockerfileRelativeToComposeFile:
            "`dockerfile:` is resolved relative to the build `context`, not to the compose file's folder."
        case .dockerfileMustBeInContext:
            "The Dockerfile does not have to be inside the context: `dockerfile: ../docker/Dockerfile` (relative to "
                + "the context) builds; only the files it copies must be inside."
        case .copyReadsOutsideContext:
            "`COPY` cannot read files outside the build context; widen `context:` (and point `dockerfile:` at the "
                + "file) or add an `additional_contexts:` entry."
        case .imageIgnoredWithBuild:
            "With both `image:` and `build:`, Compose tags the built image with the `image:` name (and tries to pull "
                + "it first when it is missing)."
        case .argsBeatBuildArgFlag:
            "`docker compose build --build-arg NAME=value` overrides the compose file's `args:` value for that build."
        case .emptyArgWithoutValue:
            "An `args:` entry without a value takes the value from the shell running Compose, else from `.env`; "
                + "if neither sets it, it is left out and the Dockerfile's `ARG` default applies, not an empty string."
        case .unknownBuildKeyIgnored:
            "Compose refuses a key `build:` does not take (a typo, or a service key such as `environment:` put "
                + "under `build:`): \"Additional property ... is not allowed\"."
        case .upNeverBuildsMissing:
            "`docker compose up` builds a service's image first when it does not exist yet; later runs reuse it."
        case .missingImageNeverPulled:
            "With both `image:` and `build:` and the image missing, `docker compose up` tries to pull `image:` first "
                + "and builds only when the pull fails; `pull_policy: build` skips the pull."
        case .noTargetFirstStage:
            "Without `target:`, the image is the last stage of the Dockerfile; set `target:` to build up to an earlier "
                + "stage."
        case .missingTargetFallsBack:
            "A `target:` that names no stage stops the build (\"target stage ... could not be found\"); it does not "
                + "fall back to the last stage."
        default:
            "The `.env` file does not reach the build by itself; reference it under `args:` (`VERSION: ${VERSION}`) "
                + "to pass a value."
        }
    }
}
