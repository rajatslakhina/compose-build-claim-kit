import Testing
@testable import ComposeBuildClaimKit

/// Answers from neighbouring domains, fresh and as a later turn of a compose build conversation, and the shapes
/// sibling kits own (`.dockerignore` placement, `ARG` scope after `FROM`): none of them is read.
struct NeighbourTests {
    static let answers: [(question: String, answer: String)] = [
        ("How do I add a build setting in Xcode?",
         "Build settings live in the target's Build Settings tab; an `.xcconfig` file can set them too, and Xcode rebuilds the target when they change."),
        ("Why is swift build slow?", "`swift build -c release` rebuilds everything the first time; later builds reuse the cache."),
        ("Gradle build types?", "Each build type in Gradle can set its own fields; `buildConfigField` values are available at runtime in BuildConfig."),
        ("Why does my Jetpack Compose preview not update?",
         "Jetpack Compose previews rebuild when the code changes; if they don't, rebuild the project and the preview picks up your changes."),
        ("How do I pass build args in GitHub Actions?",
         "With docker/build-push-action, put them under `build-args:`; they are available in RUN steps but not in the running container."),
        ("docker build without compose: are build args at runtime?",
         "No compose here: `docker build --build-arg V=1` only feeds the build, and the running container does not see `V`."),
        ("Kubernetes env vars?", "Env vars in a Deployment are set in the container at runtime; changing them restarts the pods."),
        ("How do Helm values work?", "Helm values are rendered into the manifests at install time; the image is pulled by Kubernetes."),
        ("Where does .dockerignore go?", "Put `.dockerignore` at the root of the build context; with `context: ./api` that is `api/.dockerignore`."),
        ("ARG after FROM?", "An `ARG` declared before `FROM` is only in scope for the `FROM` line; declare it again after `FROM`."),
        ("Compose ports?", "With docker compose, `8080:80` publishes container port 80 on every host interface."),
        ("What does restart: always do in compose?", "`restart: always` restarts the container whenever it exits; `docker compose restart` restarts it once.")
    ]

    @Test func freshTurnsStayQuiet() {
        for (question, answer) in Self.answers {
            #expect(checker.check(answer, context: question).flagged.isEmpty, "\(answer)")
        }
        // The shapes sibling kits own are not read at all.
        for (question, answer) in Self.answers[8...9] {
            #expect(checker.check(answer, context: question + " With docker compose build.").findings.isEmpty)
        }
    }

    /// True statements outside the fact sheet the blind sets were written from (bind mounts, frontend build-time
    /// values, `--no-build`, image-only services, the `context:` path): none is flagged.
    static let trueShapes = [
        "The `context:` path is relative to the compose file, and `dockerfile:` is relative to the context.",
        "With `build: .`, Compose uses the `Dockerfile` next to the compose file.",
        "If your source is bind-mounted, `docker compose restart web` is enough to pick up the new code.",
        "`docker compose build web && docker compose up -d` rebuilds the image and recreates the container.",
        "After you rebuild the image, `docker compose up -d` starts the new container.",
        "`args:` under `build:` is allowed as a list or a map.",
        "With `args:` listing `- GIT_SHA`: if nothing sets it and the `ARG` has no default, the value is empty in `RUN`.",
        "Pass it as a build arg; Vite inlines it during the build, so it is available to your app at runtime.",
        "With `--no-build`, `docker compose up` doesn't build a missing image.",
        "If the service only has `image:` and it isn't there locally, `docker compose up` doesn't build it; it pulls it.",
        "`COPY . .` works because only files inside the context are sent; anything outside is left behind.",
        "With a volume mount of `./src`, `docker compose restart` picks up your code changes.",
        "Compose builds the image with `docker compose build`; with `build: .` the default `Dockerfile` in the same "
            + "folder as the compose file is used.",
        "Your SwiftUI view composes the list, and the args are built when the app builds.",
        "In Jetpack Compose, the environment is built at compile time and the args are passed to the composable.",
        "`environment:` is allowed on the service, not under `build:`.",
        "`environment:` is valid at the service level, not under `build:`.",
        "When `target:` is missing, Compose uses the last stage of the Dockerfile.",
        "If the `build:` section is missing, `docker compose up` won't build the image; it pulls it.",
        "If the image does not exist yet and the service only has `image:`, `docker compose up` doesn't build it."
    ]

    /// A file with `db` on `image:` only and `web` on `build:` only: neither is pulled-then-built.
    @Test func separateImageAndBuildServices() {
        let question = "What does up do?\n```yaml\nservices:\n  db:\n    image: postgres:16\n  web:\n    build: ./web\n```"
        for text in ["`docker compose up` pulls `postgres:16` for `db` and builds `web` without pulling anything for it.",
                     "Compose doesn't try to pull `web`; it builds it from `./web`."] {
            #expect(checker.check(text, context: question).flagged.isEmpty, "\(text)")
        }
    }

    @Test func trueShapesStayQuiet() {
        for text in Self.trueShapes {
            #expect(checker.check(text, context: "How does docker compose build my image?").flagged.isEmpty,
                    "\(text)")
        }
    }

    @Test func laterTurnsStayQuiet() async {
        for (question, answer) in Self.answers {
            let ledger = BuildLedger()
            _ = await ledger.review("`docker compose restart` never builds; use `docker compose up --build`.",
                                    context: "Why does my compose service still run old code?")
            let report = await ledger.review(answer, context: question)
            #expect(report.flagged.isEmpty, "\(answer)")
        }
    }
}
