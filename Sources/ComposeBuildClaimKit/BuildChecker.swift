/// Judges claims: rules against what Compose and the engine do, file problems by what compose does with them.
struct BuildEvaluator {
    func judge(_ claim: BuildClaim) -> BuildFinding {
        switch claim.kind {
        case let .rule(rule, affirmed):
            let holds = affirmed == rule.holds
            return BuildFinding(claim: claim, severity: holds ? .holds : .wrong,
                                  correction: holds ? nil : Wording.correction(claim.kind))
        case let .problem(finding):
            return BuildFinding(claim: claim, severity: finding.isCaution ? .caution : .wrong,
                                  correction: Wording.correction(claim.kind))
        }
    }
}

/// Reads an answer's claims about building images with Docker Compose and judges each against what Docker Compose
/// and the engine do.
public struct BuildClaimChecker: Sendable {
    public let reader: BuildClaimReader

    public init() {
        reader = BuildClaimReader()
    }

    /// What the answer and its context (the question, earlier turns) show.
    public func scene(for text: String, context: String = "") -> BuildScene {
        SceneReader.read(answer: text, context: context, earlier: nil)
    }

    public func claims(in text: String, context: String = "") -> [BuildClaim] {
        reader.claims(in: text, scene: scene(for: text, context: context))
    }

    public func judge(_ claim: BuildClaim) -> BuildFinding {
        BuildEvaluator().judge(claim)
    }

    public func check(_ text: String, context: String = "") -> BuildReport {
        check(text, context: context, earlier: nil).report
    }

    /// The problems compose has with a compose file's `build:` sections, and with the Dockerfile it builds when one
    /// is given; `nil` when the text is not a compose file this reader follows.
    public func problems(in composeFile: String, dockerfile: String? = nil) -> [BuildProblemFinding]? {
        BuildProject.read(composeFile, dockerfile: dockerfile.map(DockerfileSummary.init))?.problems
    }

    func check(_ text: String, context: String,
               earlier: BuildScene?) -> (report: BuildReport, scene: BuildScene) {
        let scene = SceneReader.read(answer: text, context: context, earlier: earlier)
        let findings = reader.claims(in: text, scene: scene).map(BuildEvaluator().judge)
        return (BuildReport(findings: findings), scene)
    }
}

/// Checks the answers of one conversation in turn: a compose file shown in an earlier answer still counts for a
/// later one, and a mistake stated again after it was flagged is marked as repeated.
public actor BuildLedger {
    public struct Statistics: Sendable, Hashable {
        public var reviews = 0
        public var claims = 0
        public var flagged = 0
        public var repeated = 0
    }

    public nonisolated let checker: BuildClaimChecker
    public private(set) var statistics = Statistics()
    private var scene: BuildScene?
    private var flaggedBefore: Set<String> = []

    public init(checker: BuildClaimChecker = BuildClaimChecker()) {
        self.checker = checker
    }

    public func review(_ text: String, context: String = "") -> BuildReport {
        let (report, scene) = checker.check(text, context: context, earlier: scene)
        self.scene = scene
        // A turn that is not about building with Compose itself keeps only a mistake flagged earlier, stated again.
        let kept = scene.ownMarker ? report.findings : report.findings.filter {
            $0.severity >= .caution && flaggedBefore.contains($0.claim.repeatKey)
        }
        let findings = kept.map { finding in
            var marked = finding
            if finding.severity >= .caution, flaggedBefore.contains(finding.claim.repeatKey) {
                marked.isRepeated = true
            }
            return marked
        }
        let marked = BuildReport(findings: findings)
        flaggedBefore.formUnion(marked.flagged.map(\.claim.repeatKey))
        statistics.reviews += 1
        statistics.claims += marked.findings.count
        statistics.flagged += marked.flagged.count
        statistics.repeated += marked.repeatedCount
        return marked
    }

    /// Starts a new conversation.
    public func forget() {
        scene = nil
        flaggedBefore = []
    }
}
