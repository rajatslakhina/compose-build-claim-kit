/// What the conversation shows that a build claim is read against: the compose files, and whether the turn is about
/// building images with Docker Compose at all.
public struct BuildScene: Sendable, Hashable {
    /// The question's last compose file and the answer's last one (or the earlier turn's).
    public internal(set) var projects: [BuildProject] = []
    /// The conversation is about building with Compose at all.
    public internal(set) var aboutBuilding = false
    /// The answer shows a compose file of its own.
    public internal(set) var answerShowsFile = false
    /// This turn (its answer or question) is about building with Compose itself, not only an earlier turn.
    public internal(set) var ownMarker = false
    /// Problems in the answer's own last compose file (read against the Dockerfile it shows), without those the
    /// question's files already have: an answer quotes the broken file to explain it.
    var answerProblems: [BuildProblemFinding] = []
    /// What the question's prose speaks of: a sentence that names no subject of its own answers it.
    var questionTopics: Set<Topic> = []
    /// Topics the answer or question sets for all its sentences.
    var carried: Set<Topic> = []

    public init() {}
}

enum SceneReader {
    /// A fenced block that is a compose file: it has a top-level `services:` and none of the keys of Kubernetes
    /// manifests or CI workflows.
    static func isCompose(_ block: AnswerBlock) -> Bool {
        guard case .code = block.kind else { return false }
        let foreign = ["apiVersion:", "kind:", "jobs:", "on:", "steps:"]
        let topLevel = block.lines.filter { $0.first.map { !$0.isWhitespace } == true }
        return !topLevel.contains { line in foreign.contains { line.hasPrefix($0) } }
            && BuildProject.looksLikeCompose(block.text)
    }

    static func isDockerfile(_ block: AnswerBlock) -> Bool {
        guard case .code = block.kind else { return false }
        return DockerfileSummary.looksLikeDockerfile(block.text)
    }

    /// Words that put the conversation in Docker Compose, never a bare "build" or "image".
    static let composeWords = ["docker compose", "docker-compose", "compose file", "compose.yaml", "compose.yml",
                               "docker-compose.yml", "docker-compose.yaml", "compose project", "compose service",
                               "compose services", "compose", "services:"]
    static let notCompose = ["jetpack compose", "compose multiplatform", "composable", "@composable",
                             "compose a message", "compose an email", "compose the email", "compose the message",
                             "compose ui", "compose screen", "kotlin compose", "compose compiler", "compose preview",
                             "compose previews", "compose runtime", "compose navigation", "compose bom", "no compose",
                             "without compose", "not using compose", "no docker compose", "without docker compose",
                             "not compose", "instead of compose", "not docker compose"]
    /// Words about building with Compose: its build keys and commands, never the bare word "build".
    static let buildWords = ["build:", "args:", "build args", "build arg", "build-args", "build-arg", "build.args",
                             "--build", "dockerfile", "dockerfile:", "context:", "build context", "compose build",
                             "docker-compose build", "rebuild", "rebuilds", "rebuilt", "rebuilding", "target:",
                             "pull_policy", "build section", "build key", "build time", "build-time",
                             "during the build", "image is built", "built image", "dockerfile_inline", "--no-cache",
                             "the build", "build step", "build steps", "run step", "run steps", "run instruction",
                             "image build", "builds", "built", "build the image", "builds the image", "old code",
                             "new code", "code changes", "latest code", "stale image"]

    static func read(answer: String, context: String, earlier: BuildScene?) -> BuildScene {
        let answerBlocks = AnswerBlocks.split(answer)
        let contextBlocks = AnswerBlocks.split(context)
        let answerProjects = projects(answerBlocks)
        let contextProjects = projects(contextBlocks)
        var scene = BuildScene()
        scene.answerShowsFile = !answerProjects.isEmpty
        let shown = [contextProjects.last, answerProjects.last].compactMap(\.self)
        scene.projects = shown.isEmpty ? earlier?.projects ?? [] : shown
        let quoted = Set(projects(contextBlocks, dockerfile: dockerfile(contextBlocks)).flatMap(\.problems).map(key))
        let shownDockerfile = dockerfile(answerBlocks).map { answer in
            dockerfile(contextBlocks).map(answer.merging) ?? answer
        }
        let own = projects(answerBlocks, dockerfile: shownDockerfile).last?.problems ?? []
        scene.answerProblems = own.filter { !quoted.contains(key($0)) }
        let folded = Sentences.plain(answer + "\n" + context)
        let compose = !(answerProjects + contextProjects).isEmpty
            || Words.containsAny(folded, composeWords) && !Words.containsAny(folded, notCompose)
        scene.ownMarker = compose && Words.containsAny(folded, buildWords)
        scene.aboutBuilding = earlier?.aboutBuilding == true || scene.ownMarker
        let questionProse = contextBlocks.filter { $0.kind == .prose }.map(\.text).joined(separator: " ")
        scene.questionTopics = Topics.of(questionProse)
        scene.carried = Topics.of(answer + "\n" + context).intersection(Topic.carried)
        let services = (answerProjects + contextProjects).flatMap(\.services)
        if services.contains(where: { !$0.bareArgs.isEmpty }) { scene.carried.insert(.noValue) }
        let named = Topics.of(answer + "\n" + context)
        if services.contains(where: \.hasImage) || named.contains(.imageKey) && named.contains(.buildKey) {
            scene.carried.insert(.imageAndBuild)
        }
        return scene
    }

    static func projects(_ blocks: [AnswerBlock], dockerfile: DockerfileSummary? = nil) -> [BuildProject] {
        blocks.filter(isCompose).compactMap { BuildProject.read($0.text, dockerfile: dockerfile) }
    }

    /// The one Dockerfile the blocks show; `nil` when they show none or several.
    static func dockerfile(_ blocks: [AnswerBlock]) -> DockerfileSummary? {
        let dockerfiles = blocks.filter(isDockerfile)
        return dockerfiles.count == 1 ? dockerfiles.first.map { DockerfileSummary($0.text) } : nil
    }

    static func key(_ finding: BuildProblemFinding) -> String {
        "\(finding.problem):\(finding.subject):\(finding.detail)"
    }
}
