# ComposeBuildClaimKit

Ask a model why your container still runs old code, or why a `RUN` step prints an empty value, and the mistakes are
specific. "Values under `build: args:` become environment variables in the running container": only the build sees
them. "Compose passes `environment:` to the build too, so `RUN` can use it": the build sees it empty. "`docker compose
up` notices the Dockerfile changed and rebuilds": it reuses the image it has. "`docker compose restart` rebuilds the
image": it never builds. "`dockerfile:` is relative to the compose file": it is relative to the build context.
"`COPY ../shared` works as long as the folder exists": nothing outside the context is ever read.

ComposeBuildClaimKit reads what an answer says about building images with Docker Compose (build args against runtime
environment, `ARG` declarations, when `up` builds or rebuilds, `restart`, the `dockerfile:` path and the context,
`COPY` and the context, `image:` with `build:`, `--build-arg` against `args:`, value-less args, `.env` and the build,
unknown `build:` keys, `target:`) and checks it against what Docker Compose 2.32.4 does, measured with both the
default builder (BuildKit in the daemon) and the classic builder. Where the answer shows a compose file, it reports
the `build:` problems compose refuses; where it also shows the Dockerfile, it reports args the Dockerfile never
declares, `RUN` steps that read runtime-only variables, and a `target:` that names no stage. It is part of an
ecosystem of Swift packages around
[ProviderGatewayKit](https://github.com/rajatslakhina/foundation-model-provider-gateway): the gateway gets the answer,
this kit says which parts of it are wrong and what is true instead.

![Architecture](Screenshots/architecture.svg)

## What it checks

**Statements** (17 rule pairs; each wrong statement has a correction):

| Rule (wrong) | What holds instead |
|---|---|
| `argsReachRuntime` | `build: args:` reach only the build, unless the Dockerfile copies one into an `ENV` |
| `environmentReachesBuild` | `environment:` and `env_file:` reach only the running container; `RUN` sees them empty |
| `undeclaredArgReachesBuild` | an `args:` key reaches `RUN` only with `ARG NAME` (proxy args excepted) |
| `upRebuildsChanges` | `docker compose up` reuses the existing image; `up --build` rebuilds |
| `restartRebuilds` | `docker compose restart` never builds |
| `dockerfileRelativeToComposeFile` | `dockerfile:` is resolved relative to the build `context` |
| `dockerfileMustBeInContext` | the Dockerfile may live outside the context (`dockerfile: ../docker/Dockerfile`) |
| `copyReadsOutsideContext` | `COPY` never reads files outside the build context |
| `imageIgnoredWithBuild` | with `image:` and `build:`, the built image is tagged with the `image:` name |
| `argsBeatBuildArgFlag` | `docker compose build --build-arg` overrides the file's `args:` |
| `emptyArgWithoutValue` | a value-less `args:` entry takes the shell's value, else `.env`'s, else it is left out |
| `dotenvReachesBuild` | `.env` reaches the build only through interpolation (`VERSION: ${VERSION}`) |
| `unknownBuildKeyIgnored` | `config` refuses an unknown key under `build:` ("Additional property ... is not allowed") |
| `upNeverBuildsMissing` | `docker compose up` builds an image that does not exist yet |
| `missingTargetFallsBack` | a `target:` that names no stage stops the build |
| `missingImageNeverPulled` | with `image:` + `build:` and the image missing, `up` tries a pull first |
| `noTargetFirstStage` | without `target:`, the image is the last stage |

**File problems** (the answer's own compose file, read against the Dockerfile it shows):

| Problem | What compose does |
|---|---|
| `unknownBuildKey` | `config` refuses a key `build:` does not take (a typo, or `environment:`/`image:` put under `build:`) |
| `argsNotMapping` | `config` refuses `args:` as one string or with a list/mapping value |
| `wrongType` | `config` refuses `build:` as a list and `cache_from:` as one string |
| `dockerfileAndInline` | `config` refuses `dockerfile:` and `dockerfile_inline:` together |
| `argNotDeclared` (caution) | an `args:` key the Dockerfile never declares with `ARG`: no `RUN` step sees it |
| `runtimeValueInBuild` (caution) | a `RUN` step reads a variable set only under `environment:`: empty unless the base image sets it |
| `targetNotFound` | `target:` names no stage: the build stops ("target stage ... could not be found") |

Cross-file problems need exactly one built service and exactly one Dockerfile in the answer; a Dockerfile in the
question adds its stages and declarations (an answer often shows only part of it).

## Install

```swift
.package(url: "https://github.com/rajatslakhina/compose-build-claim-kit.git", from: "1.0.0")
```

```swift
.product(name: "ComposeBuildClaimKit", package: "compose-build-claim-kit")
```

No dependencies. Swift 6, macOS 13, iOS 16, tvOS 16, watchOS 9.

## Usage

```swift
import ComposeBuildClaimKit

let checker = BuildClaimChecker()
let report = checker.check(answer, context: question)
switch report.verdict {
case .noClaims, .verified: break
case .caution, .wrong:
    for correction in report.corrections { print(correction) }
}

// The problems compose has with a file's `build:` sections, read against a Dockerfile when you have one.
let problems = checker.problems(in: yaml, dockerfile: dockerfileText)   // [.unknownBuildKey, .targetNotFound, ...]

// A conversation: a turn that is not about building with Compose keeps only a mistake flagged earlier and stated
// again.
let ledger = BuildLedger()
let first = await ledger.review(answer, context: question)
let later = await ledger.review(followUp)
```

With [ProviderGatewayKit](https://github.com/rajatslakhina/foundation-model-provider-gateway), check the routed
answer before showing it:

```swift
let response = try await gateway.complete(request)
let report = await ledger.review(response.text, context: request.lastUserMessage)
```

## Architecture

- `SceneReader` finds the turn's compose files and Dockerfile, the answer's own file problems, and whether the turn
  is about building with Compose at all: a compose file or a Compose word, plus a build word (`build:`, `args:`,
  `dockerfile`, `--build`, "the build", "rebuild"...), never a bare "image" or "build". "Jetpack Compose" and "no
  Compose involved" close the gate.
- `BuildProject` / `BuildSectionReader` read each service's `build:` (short and long form, `args:` as list or map,
  `target:`, the keys `config` accepts) and `environment:` with a small YAML subset; `DockerfileSummary` reads `ARG`,
  `ENV`, stage names and the variables `RUN` expands (names a `RUN` line assigns itself are skipped).
- `BuildClaimReader` splits prose into sentences and clauses, drops quoted text, headings, blockquotes, tables and
  instructions, splits off a leading condition (`if`, `when`, `after`, `since`...), and rewrites contrasts so a
  negation stays with its clause ("rather than X" becomes "; not X"). `Topics` says what a clause and its sentence
  speak of; a sentence with no subject of its own takes the question's.
- `RuleCues` hold the 17 rule pairs as topic + phrase + negation. Phrases that fit a neighbouring truth carry their
  own guard: "the build sees it empty" is the holds side, "every `up` rebuilds" is right under `pull_policy: build`,
  "a restart picks up the new code" is right when the code is mounted, "`up` notices the change" is right for an
  edited mapping. `--build-arg` precedence is read from whichever side is named last before the verb.
- `BuildEvaluator` turns claims into findings with a correction; `BuildLedger` (an actor) carries the files and the
  flagged mistakes across a conversation.

## Demo

`swift run ComposeBuildClaimDemo` checks three answers to one question and runs a two-turn ledger. Real output:

![Demo output](Screenshots/demo-output.svg)

## How the rules were settled

Every rule and file problem rests on a measurement on this Mac (Docker Compose 2.32.4, Engine 27.4 on colima,
`alpine:3.20`), with one documented choice that was not measured: `BUILDKIT_*` args and `SOURCE_DATE_EPOCH`, which
BuildKit reads itself, are not reported as undeclared; `Scripts/oracle/` holds the scripts and their JSON, and `Scripts/oracle/FACTS.md` the fact sheet.

- **30 build cases, each run twice:** with the default builder (BuildKit inside the daemon; `docker buildx` is not
  installed) and with `DOCKER_BUILDKIT=0`, in a fresh folder, clean environment, `--no-cache`, cleaned up in a
  `finally`. The two builders agreed on every rule. They differ on one case the kit stays silent on: `COPY
  ../shared/x.txt` with a same-named file inside the context. BuildKit clamps `..` to the context root and copies
  the inside file, the classic builder stops with "forbidden path outside the build context". So "the build fails" is
  not judged; "it reads the file outside" is.
- Values the build and the container see were read from a `RUN` step that writes them to a file and a `CMD` that
  prints both. Measured: args reach `RUN` but not the container; `ARG` + `ENV` carries one in; `environment:` and
  `env_file:` reach only the container; an undeclared arg is empty in `RUN` (classic warns "build-args [X] were not
  consumed") except `HTTP_PROXY` and the other proxy args; `--build-arg` beats `args:`; a value-less arg takes the
  shell's value, else `.env`'s, else it is left out and the `ARG` default applies; `.env` alone does not reach the
  build, `${V}` does.
- `up` builds a missing image, reuses it after a Dockerfile edit (old code runs), `restart` keeps it, `up --build`
  rebuilds, `pull_policy: build` rebuilds every time. `dockerfile:` resolves from the context; a Dockerfile in
  `../docker/` builds. `image:` + `build:` tags the build and, with the image missing, `up` tries a pull first
  ("connection refused") and then builds. `target:` picks the stage (matched without case: `target: DEV` built `AS dev` and
  `target: dev` built `AS Dev`, with both builders); none means the last; a missing one stops the
  build.
- **22 `docker compose config` cases and 39 candidate `build:` keys** settled which files compose refuses before
  building; `ParityTests` replays the 19 cases the reader models and all 39 keys.

## Quality

![Quality gates](Screenshots/quality-gates.svg)

- Build: 0 errors, 0 warnings. Tests: 36 in 8 suites (Swift Testing; a parameterised test counts once), all passing (`--no-parallel`).
- Coverage: 100.00% of lines (1725) and functions (524) on all 23 library files; regions 99.63%. (The raw TOTAL row also
  counts SwiftPM's generated `test_entry_point.swift` and `resource_bundle_accessor.swift`.)
- SwiftLint 0.63.2 `--strict`: 0 violations (tool-verified).
- Blind answer sets, written by agents that saw the fact sheet and never the code; all are test suites:
  - Sets 1 and 2, measured at the first build before any tuning: **4 of 40 and 4 of 30 correct answers flagged, 5 of
    10 and 5 of 10 wrong caught**, 0 and 1 of 10 neighbours read. Fixed structurally: `pull_policy: build` and value-less
    entries carried through the answer, `restart`/`COPY` claims needing the clause to name them, "sees them empty" as the
    holds side, a joint that had swallowed a "not", a too-wide "not Compose" phrase, and three facts that had no rule
    yet (unknown keys, `up` building a missing image, a missing `target:`).
  - Set 3, held back and measured once after that: **2 of 40 correct flagged, 6 of 10 caught**, 0 of 10 neighbours
    read. Fixed: "during the build sees them empty" (the phrase "the build sees" inside it), `.env` claims in a sentence
    about interpolation, `context: ./app` read as a wider context, "`--build-arg` is ignored" as precedence; two facts
    got rule pairs (pull first, last stage).
  - An advisor's probe set of 16 true statements outside the fact sheet (bind mounts, `--no-build`, image-only
    services, the `context:` path, Vite build-time values) flagged 12; fixed by family, all 16 are a test suite.
  - Set 4, held back, measured once after those fixes: **3 of 40 correct flagged, 4 of 10 caught**, 0 of 10
    neighbours read. Fixed: a sentence naming `ENV` is the route that does carry an arg in, "the rebuild" as a noun,
    `--build` anywhere in the sentence, "those must be inside the context" after a `COPY` sentence.
  - Set 5, written after every other fix and **measured once on the final tree: 1 of 40 correct flagged, 4 of 5
    caught**, 0 of 5 neighbours read. That is this kit's blind rate. Half of its correct answers also carry true
    statements from outside the fact sheet (bind mounts, named volumes, Vite build-time values, `--pull`, `--no-build`).
    The flag: "To get a value into the build:", a purpose lead-in read as a claim; a clause that opens with "to" now
    states nothing.
  - Set 5's prompt named the outside-the-sheet topics, and they overlap the families fixed before it, so its rate is
    an upper bound on how well those families generalise, not proof that others are clean.
  - **1.0.1 (same day):** a final probe of six true statements in the three families widened last (`db` on `image:`
    only and `web` on `build:` only, "`environment:` is allowed on the service, not under `build:`", "when `target:`
    is missing, Compose uses the last stage", "if the `build:` section is missing, `up` pulls") flagged all six in
    1.0.0. Narrowed toward silence: pull-first needs one service with both keys (or both in the sentence), the
    unknown-key wrong side needs "under `build:`" in its clause or a typo word, a missing target needs a stage word, a
    missing image needs "image" next to "missing". All six are a test suite.
  - After the last fixes: sets 1-5 flag 0 correct answers and catch 10, 10, 8 and 6 of 10, and 4 of 5. Misses left: the default
    image name (`<project>-<service>`, not modelled), proxy args needing `ARG` (the proxy family is left alone),
    `args: VERSION=1` "split for you", and a value-less entry written without backticks in the question.
  - Every neighbour answer of the sets, fed as a later turn after a compose build turn, stays quiet.
- Cross-kit: the siblings at their released versions (ComposeClaimKit, ComposeMergeClaimKit, ComposeNetworkClaimKit,
  ComposeCommandClaimKit, ComposeRestartClaimKit, ComposeStopClaimKit, ComposeDependsOnClaimKit, ComposeVolumeClaimKit,
  ComposeProfileClaimKit, ComposeSecretClaimKit, HealthcheckClaimKit, DockerfileClaimKit, YAMLClaimKit,
  ComposePublishClaimKit, DockerignoreClaimKit, EntrypointClaimKit) flag two correct answers of sets 1-5: ComposeVolumeClaimKit
  marks set 2's c28 (a Dockerfile outside the context) and DockerignoreClaimKit marks set 5's c28 (where
  `.dockerignore` goes) wrong; both are open items for those kits. This
  kit reads none of the 963 answers in the sibling blind sets kept as JSON (ComposeNetworkClaimKit,
  ComposePublishClaimKit, ComposeRestartClaimKit, ComposeStopClaimKit) after one fix ("`up` notices the change and
  recreates the container" for an edited port mapping is true).
- Linux (`swift:6.0`): 0 warnings, 0 errors, all tests pass, demo output md5-identical to macOS (`a9702f59...`).

## Limits

- Tables, diffs and YAML fragments without `services:` are not read as the answer's file.
- A turn that names neither Compose nor a compose file, or no build word, is not read: plain `docker build
  --build-arg` answers stay unchecked.
- Cross-file problems need one built service and one Dockerfile; a base image's own `ENV` is not known, which is why
  `runtimeValueInBuild` is a caution.
- YAML scalar types are not kept, so `target: 1` and `build: 1` (refused by `config` as numbers) are not reported.
- Not judged: the default image name, `additional_contexts`, `ssh`, `secrets`, cache options, platforms, remote (git)
  contexts, `dockerfile_inline` contents, and whether a build fails (builders differ).

## License

MIT
