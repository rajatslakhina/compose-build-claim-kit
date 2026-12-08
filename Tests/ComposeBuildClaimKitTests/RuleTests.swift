import Testing
@testable import ComposeBuildClaimKit

/// Each rule stated wrongly and stated as it holds, read from one sentence.
struct RuleTests {
    @Test(arguments: [
        ("Values under `build: args:` become environment variables in the running container.",
         BuildRule.argsReachRuntime, true),
        ("Build args are only available while the image is built; the running container doesn't see them.",
         .argsReachRuntime, false),
        ("Compose exports build args into the running container as well.", .argsReachRuntime, true),
        ("Build args don't reach the running container.", .argsReachRuntime, false),
        ("Build args come up empty in the running container.", .argsReachRuntime, false),
        ("Values under `environment:` are passed to the build too, so `RUN` can use them.",
         .environmentReachesBuild, true),
        ("Values under `environment:` are set only when the container runs; a `RUN` step does not see them.",
         .environmentReachesBuild, false),
        ("`env_file:` is loaded before the build, so `RUN` steps see it.", .environmentReachesBuild, true),
        ("During the build, a `RUN` step sees the `environment:` values empty.", .environmentReachesBuild, false),
        ("Every key under `args:` is automatically available in `RUN`, even without an `ARG` line.",
         .undeclaredArgReachesBuild, true),
        ("A key under `args:` reaches `RUN` steps only if the Dockerfile declares it with `ARG`.",
         .undeclaredArgReachesBuild, false),
        ("You don't need to declare build args with `ARG` in the Dockerfile.", .undeclaredArgReachesBuild, true),
        ("`docker compose up` checks the Dockerfile and rebuilds the image whenever it changes.",
         .upRebuildsChanges, true),
        ("`docker compose up` reuses the image it built before.", .upRebuildsChanges, false),
        ("`docker compose up` does not rebuild when the Dockerfile changes.", .upRebuildsChanges, false),
        ("`docker compose restart` rebuilds the image with your latest code.", .restartRebuilds, true),
        ("`docker compose restart` never builds; it only restarts the existing containers.", .restartRebuilds, false),
        ("The `dockerfile:` path is relative to the compose file.", .dockerfileRelativeToComposeFile, true),
        ("The `dockerfile:` path is relative to the build context, not to the compose file.",
         .dockerfileRelativeToComposeFile, false),
        ("The Dockerfile must be inside the build context.", .dockerfileMustBeInContext, true),
        ("The Dockerfile can live outside the build context.", .dockerfileMustBeInContext, false),
        ("The Dockerfile can't be outside the context.", .dockerfileMustBeInContext, true),
        ("A Dockerfile outside the context is allowed.", .dockerfileMustBeInContext, false),
        ("`COPY ../shared /app` works as long as the folder exists.", .copyReadsOutsideContext, true),
        ("`COPY ../shared /app` can't read files outside the build context.", .copyReadsOutsideContext, false),
        ("`COPY` can only read files inside the context, so `../shared` is out of reach.",
         .copyReadsOutsideContext, false),
        ("With `image:` and `build:` both set, Compose ignores `image:`.", .imageIgnoredWithBuild, true),
        ("With `image: myorg/api:dev` and `build: .`, Compose tags the built image `myorg/api:dev`.",
         .imageIgnoredWithBuild, false),
        ("The compose file's `args:` always win over `--build-arg`.", .argsBeatBuildArgFlag, true),
        ("`docker compose build --build-arg V=2` overrides the value under `args:`.", .argsBeatBuildArgFlag, false),
        ("`--build-arg` does not override the `args:` in the compose file.", .argsBeatBuildArgFlag, true),
        ("The values in `args:` don't win over `--build-arg`.", .argsBeatBuildArgFlag, false),
        ("An `args:` entry like `- GIT_SHA` without a value is passed as an empty string.",
         .emptyArgWithoutValue, true),
        ("An `args:` entry like `- GIT_SHA` with no value takes its value from your shell.",
         .emptyArgWithoutValue, false),
        ("Variables in `.env` are automatically available in the Dockerfile during the build.",
         .dotenvReachesBuild, true),
        ("The `.env` file reaches the build only through interpolation like `${VERSION}` under `args:`.",
         .dotenvReachesBuild, false),
        ("A typo like `contxt:` under `build:` is silently ignored.", .unknownBuildKeyIgnored, true),
        ("Compose refuses a typo like `contxt:` under `build:`.", .unknownBuildKeyIgnored, false),
        ("Unknown keys under `build:` aren't checked.", .unknownBuildKeyIgnored, true),
        ("Unknown keys under `build:` are not allowed.", .unknownBuildKeyIgnored, false),
        ("`docker compose up` never builds a missing image on its own.", .upNeverBuildsMissing, true),
        ("If the image does not exist yet, `docker compose up` builds it first.", .upNeverBuildsMissing, false),
        ("When `target:` names a stage that doesn't exist, the build falls back to the last stage.",
         .missingTargetFallsBack, true),
        ("When `target:` names a missing stage, the build fails.", .missingTargetFallsBack, false),
        ("A typo in `target:` stops the build rather than quietly falling back to the last stage.",
         .missingTargetFallsBack, false)
    ])
    func statement(text: String, rule: BuildRule, affirmed: Bool) {
        #expect(rules(text)[rule] == affirmed, "\(text)")
    }

    @Test func rulePairs() {
        for rule in BuildRule.allCases {
            #expect(rule.opposite.opposite == rule)
            #expect(rule.holds != rule.opposite.holds)
            #expect(!rule.correction.isEmpty)
            let (canonical, affirmed) = rule.canonical(affirmed: true)
            #expect(!canonical.holds && affirmed == !rule.holds)
        }
    }

    @Test(arguments: [
        "With `pull_policy: build` set, every `docker compose up` rebuilds the image.",
        "Set `pull_policy: build`, so each `up` rebuilds it.",
        "`docker compose up --build` rebuilds the image.",
        "If you later change the mapping, `docker compose up` notices the change and recreates the container.",
        "Use `build.args` with a matching `ARG` instead.",
        "So `restart` is fine when only the process needs a restart, but anything baked in with `COPY` needs a rebuild.",
        "A Dockerfile outside the context is allowed; it's only `COPY` that's limited to the context.",
        "Without `image:`, Compose names the built image after the project and service.",
        "Move the context up with `context: ..` and `COPY ../shared` works.",
        "The `HTTP_PROXY` build arg reaches `RUN` even without an `ARG` line.",
        "Rebuild with `docker compose up --build`.",
        "Many people think `docker compose up` rebuilds the image automatically.",
        "To get a value into the build:"
    ])
    func statesNothingWrong(text: String) {
        #expect(checker.check(text, context: plainQuestion).flagged.isEmpty, "\(text)")
    }

    @Test func precedenceReadsTheLastNamedSide() {
        #expect(rules("With `args:` in the file, `--build-arg V=2` still overrides the value.")[.argsBeatBuildArgFlag]
            == false)
        #expect(rules("With `--build-arg V=2`, the compose file's `args:` still win.")[.argsBeatBuildArgFlag] == true)
        #expect(rules("`--build-arg V=cli` is ignored when the compose file sets `V` under `args:`.")[
            .argsBeatBuildArgFlag] == true)
    }

    @Test func precedenceNeedsASubject() {
        #expect(rules("It overrides everything with `--build-arg`.").isEmpty)
        #expect(rules("You can override it with `--build-arg`.").isEmpty)
        #expect(rules("Pass `--build-arg V=2` to the build.").isEmpty)
    }
}
