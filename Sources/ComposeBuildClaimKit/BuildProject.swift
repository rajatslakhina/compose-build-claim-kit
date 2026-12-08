/// One service's build settings, as Docker Compose 2.32.4 reads them.
public struct BuildService: Sendable, Hashable {
    public let name: String
    /// The line of the service's `build:` key.
    public let line: Int
    /// The keys under `args:`.
    public let args: [String]
    /// The keys under `args:` given without a value (`- GIT_SHA`, `GIT_SHA:`).
    public let bareArgs: [String]
    /// `target:`, when set.
    public let target: String?
    /// The keys the service sets under `environment:` (map or `KEY=value` list).
    public let environment: Set<String>
    /// The service also sets `image:`.
    public let hasImage: Bool
}

/// The `build:` sections of a compose file's services, and the problems compose has with them.
public struct BuildProject: Sendable, Hashable {
    public let services: [BuildService]
    public let problems: [BuildProblemFinding]

    /// The keys `config` accepts under `build:` (2.32.4), besides `x-` extensions.
    static let buildKeys: Set<String> = ["context", "dockerfile", "dockerfile_inline", "args", "ssh", "labels",
                                         "cache_from", "cache_to", "no_cache", "additional_contexts", "network",
                                         "pull", "target", "shm_size", "extra_hosts", "isolation", "privileged",
                                         "secrets", "tags", "ulimits", "platforms", "entitlements"]

    /// Reads a compose file, and the Dockerfile it builds when one is given; `nil` when the text is not a compose
    /// file this reader follows.
    public static func read(_ source: String, dockerfile: DockerfileSummary? = nil) -> BuildProject? {
        guard looksLikeCompose(source), let root = try? ComposeYAML.parse(source),
              let entries = root["services"]?.entries else { return nil }
        var problems: [BuildProblemFinding] = []
        var services: [BuildService] = []
        for entry in entries {
            guard let build = entry.value.entry("build") else { continue }
            let service = BuildSectionReader(service: entry.key, build: build,
                                             environment: entry.value["environment"],
                                             hasImage: entry.value["image"] != nil)
            problems += service.problems
            services.append(service.result)
        }
        if let dockerfile, services.count == 1, let service = services.first {
            problems += crossProblems(service, dockerfile: dockerfile)
        }
        return BuildProject(services: services, problems: problems)
    }

    /// What the one built service's settings come to against the Dockerfile.
    static func crossProblems(_ service: BuildService, dockerfile: DockerfileSummary) -> [BuildProblemFinding] {
        var found: [BuildProblemFinding] = []
        for arg in service.args where !dockerfile.provides(arg) {
            found.append(BuildProblemFinding(problem: .argNotDeclared, subject: service.name, line: service.line,
                                             detail: arg, isCaution: true))
        }
        for name in dockerfile.runVariables.sorted() where service.environment.contains(name)
            && !dockerfile.provides(name) && !service.args.contains(name) {
            // A caution: the base image's own `ENV` may set it.
            found.append(BuildProblemFinding(problem: .runtimeValueInBuild, subject: service.name,
                                             line: service.line, detail: name, isCaution: true))
        }
        if let target = service.target, !dockerfile.stages.contains(target.lowercased()) {
            found.append(BuildProblemFinding(problem: .targetNotFound, subject: service.name, line: service.line,
                                             detail: target))
        }
        return found
    }

    public func service(named name: String) -> BuildService? {
        services.first { $0.name == name }
    }

    static func looksLikeCompose(_ text: String) -> Bool {
        text.components(separatedBy: "\n").contains { $0.hasPrefix("services:") }
    }
}

/// Reads one service's `build:` entry the way Docker Compose 2.32.4 does.
struct BuildSectionReader {
    let problems: [BuildProblemFinding]
    let result: BuildService

    init(service: String, build: ComposeEntry, environment: ComposeNode?, hasImage: Bool) {
        var found: [BuildProblemFinding] = []
        func report(_ problem: BuildProblem, _ detail: String) {
            found.append(BuildProblemFinding(problem: problem, subject: service, line: build.line, detail: detail))
        }
        if build.value.items != nil { report(.wrongType, "build") }
        for entry in build.value.entries ?? [] where !BuildProject.buildKeys.contains(entry.key)
            && !entry.key.hasPrefix("x-") {
            report(.unknownBuildKey, entry.key)
        }
        var args: [String] = []
        var bare: [String] = []
        if let field = build.value["args"] {
            if let keys = Self.args(field) { args = keys } else { report(.argsNotMapping, "args") }
            bare = Self.bareArgs(field)
        }
        if build.value["cache_from"]?.text != nil { report(.wrongType, "cache_from") }
        if build.value["dockerfile"] != nil, build.value["dockerfile_inline"] != nil {
            report(.dockerfileAndInline, "dockerfile")
        }
        problems = found
        result = BuildService(name: service, line: build.line, args: args, bareArgs: bare,
                              target: build.value["target"]?.text, environment: Self.keys(environment),
                              hasImage: hasImage)
    }

    /// The keys of an `args:` list or map; `nil` when compose refuses its shape.
    static func args(_ node: ComposeNode) -> [String]? {
        switch node {
        case let .map(entries):
            entries.allSatisfy { $0.value.text != nil || $0.value == .null } ? entries.map(\.key) : nil
        case let .list(items):
            items.allSatisfy { $0.text != nil } ? items.compactMap { $0.text.map(name) } : nil
        case .null:
            []
        case .scalar:
            nil
        }
    }

    /// The entries of an `args:` list or map that have no value.
    static func bareArgs(_ node: ComposeNode) -> [String] {
        switch node {
        case let .map(entries): entries.filter { $0.value == .null }.map(\.key)
        case let .list(items): items.compactMap(\.text).filter { !$0.contains("=") }
        default: []
        }
    }

    static func name(_ item: String) -> String {
        String(item.prefix { $0 != "=" }).trimmed
    }

    /// The keys of an `environment:` map or `KEY=value` list.
    static func keys(_ node: ComposeNode?) -> Set<String> {
        switch node {
        case let .map(entries)?: Set(entries.map(\.key))
        case let .list(items)?: Set(items.compactMap { $0.text.map(name) })
        default: []
        }
    }
}
