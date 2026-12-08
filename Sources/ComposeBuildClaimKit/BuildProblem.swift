/// Something in a compose file's `build:` section that Docker Compose 2.32.4 refuses, or that builds differently
/// from what the file says, read against the Dockerfile the answer shows.
public enum BuildProblem: String, Sendable, Hashable, CaseIterable {
    /// A key `build:` does not have (`contxt:`, or a service key such as `environment:` put under `build:`).
    /// `config` refuses it ("Additional property ... is not allowed").
    case unknownBuildKey
    /// `args:` as one string, or an `args:` value that is itself a list or a mapping. `config` refuses it.
    case argsNotMapping
    /// `build:` as a list, or `cache_from:` as one string. `config` refuses it.
    case wrongType
    /// `dockerfile:` and `dockerfile_inline:` together. `config` refuses them ("mutually exclusive").
    case dockerfileAndInline
    /// A key under `args:` the Dockerfile never declares with `ARG`: no `RUN` step sees it.
    case argNotDeclared
    /// A `RUN` step reads a variable the service sets only under `environment:`: the build sees it empty unless the
    /// base image sets it.
    case runtimeValueInBuild
    /// `target:` names a stage the Dockerfile does not have: the build stops ("target stage ... could not be found").
    case targetNotFound

    /// Compose refuses the file before anything is built.
    public var refusedByConfig: Bool {
        [.unknownBuildKey, .argsNotMapping, .wrongType, .dockerfileAndInline].contains(self)
    }
}

/// One problem, where it is.
public struct BuildProblemFinding: Sendable, Hashable {
    public let problem: BuildProblem
    /// The service.
    public let subject: String
    /// The file line of the key.
    public let line: Int
    /// The key, arg, variable or stage in question.
    public let detail: String
    /// Only a problem in some setups: an undeclared arg may simply be unused, a base image may set a variable.
    public let isCaution: Bool

    public init(problem: BuildProblem, subject: String, line: Int, detail: String, isCaution: Bool = false) {
        self.problem = problem
        self.subject = subject
        self.line = line
        self.detail = detail
        self.isCaution = isCaution
    }
}
