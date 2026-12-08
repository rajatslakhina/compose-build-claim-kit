/// What a Dockerfile declares and reads, as far as the build problems need: `ARG` and `ENV` names, stage names, and
/// the variables `RUN` steps expand.
public struct DockerfileSummary: Sendable, Hashable {
    public private(set) var args: Set<String> = []
    public private(set) var envs: Set<String> = []
    /// Stage names, lowercased: Docker matches `target:` without case.
    public private(set) var stages: Set<String> = []
    /// Variables `RUN` steps expand (`$NAME`, `${NAME}`, `${NAME:-x}`).
    public private(set) var runVariables: Set<String> = []

    /// The predefined proxy args: they reach `RUN` steps without `ARG`.
    static let proxyArgs: Set<String> = ["HTTP_PROXY", "HTTPS_PROXY", "FTP_PROXY", "NO_PROXY", "ALL_PROXY"]

    public init(_ source: String) {
        for line in Self.instructions(source) {
            let words = line.split(whereSeparator: \.isWhitespace).map(String.init)
            guard let keyword = words.first?.uppercased() else { continue }
            let rest = Array(words.dropFirst()).filter { !$0.hasPrefix("--") }
            switch keyword {
            case "ARG":
                args.formUnion(rest.map { Self.name(of: $0) })
            case "ENV":
                let named = rest.first?.contains("=") == true ? rest.filter { $0.contains("=") } : Array(rest.prefix(1))
                envs.formUnion(named.map { Self.name(of: $0) })
            case "FROM":
                if rest.count >= 3, rest[rest.count - 2].uppercased() == "AS" {
                    stages.insert(rest[rest.count - 1].lowercased())
                }
            case "RUN":
                runVariables.formUnion(Self.variables(in: line).subtracting(Self.assigned(in: line)))
            default:
                break
            }
        }
    }

    /// Whether a block's text is a Dockerfile: its first instruction is `FROM` (or `ARG` before it, or a `# syntax`
    /// line).
    static func looksLikeDockerfile(_ text: String) -> Bool {
        let first = instructions(text).first?.split(whereSeparator: \.isWhitespace).first?.uppercased()
        return first == "FROM" || first == "ARG" && instructions(text).contains { $0.uppercased().hasPrefix("FROM ") }
    }

    /// Instruction lines with continuations joined and comments dropped.
    static func instructions(_ source: String) -> [String] {
        var joined: [String] = []
        var current = ""
        for raw in source.components(separatedBy: "\n") {
            let line = raw.trimmed
            if current.isEmpty, line.isEmpty || line.hasPrefix("#") { continue }
            if line.hasSuffix("\\") {
                current += String(line.dropLast()) + " "
            } else {
                joined.append(current + line)
                current = ""
            }
        }
        if !current.isEmpty { joined.append(current) }
        return joined
    }

    /// Names a `RUN` line sets itself (`export X=1 && echo $X`, `X=1 make`).
    static func assigned(in line: String) -> Set<String> {
        let words = line.split { $0.isWhitespace || $0 == ";" || $0 == "&" || $0 == "|" }
        return Set(words.compactMap { (word: Substring) -> String? in
            let name = word.prefix { $0 != "=" }
            guard name.count < word.count, !name.isEmpty,
                  name.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "_" }) else { return nil }
            return String(name)
        })
    }

    /// This Dockerfile with what another copy of it (the question's) declares: an answer may show only part of it.
    func merging(_ other: DockerfileSummary) -> DockerfileSummary {
        var merged = self
        merged.args.formUnion(other.args)
        merged.envs.formUnion(other.envs)
        merged.stages.formUnion(other.stages)
        return merged
    }

    static func name(of word: String) -> String {
        String(word.prefix { $0 != "=" })
    }

    static func variables(in line: String) -> Set<String> {
        var names: Set<String> = []
        var rest = Substring(line)
        while let dollar = rest.firstIndex(of: "$") {
            var after = rest[rest.index(after: dollar)...]
            if after.first == "{" { after = after.dropFirst() }
            let name = after.prefix { $0.isLetter || $0.isNumber || $0 == "_" }
            if let first = name.first, !first.isNumber { names.insert(String(name)) }
            rest = after
        }
        return names
    }

    /// Whether the build can give a `RUN` step this variable without `environment:`: declared, set, predefined, or
    /// one the shell sets.
    func provides(_ name: String) -> Bool {
        args.contains(name) || envs.contains(name) || Self.proxyArgs.contains(name.uppercased())
            || name.hasPrefix("BUILDKIT_") || name == "SOURCE_DATE_EPOCH"
            || ["HOME", "PATH", "PWD", "SHELL", "USER", "HOSTNAME", "TERM"].contains(name)
    }
}
