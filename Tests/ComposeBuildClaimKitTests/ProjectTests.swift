import Testing
@testable import ComposeBuildClaimKit

/// What the reader finds in compose files' `build:` sections and in a Dockerfile.
struct ProjectTests {
    @Test func configRefusals() {
        #expect(problems(file("contxt: .")) == [.unknownBuildKey])
        #expect(problems(file("context: .", "environment:", "  A: b")) == [.unknownBuildKey])
        #expect(problems(file("context: .", "x-note: fine")).isEmpty)
        #expect(problems(file("context: .", "args: VERSION=1")) == [.argsNotMapping])
        #expect(problems(file("context: .", "args:", "  OPTS:", "    a: 1")) == [.argsNotMapping])
        #expect(problems(file("context: .", "args:", "  - {V: 1}")) == [.argsNotMapping])
        #expect(problems(file("context: .", "args:", "  - V=1", "  - W")).isEmpty)
        #expect(problems(file("context: .", "args:", "  V: 1", "  W:")).isEmpty)
        #expect(problems(file("context: .", "args:")).isEmpty)
        #expect(problems(file("context: .", "cache_from: myimage")) == [.wrongType])
        #expect(problems(file("context: .", "cache_from:", "  - myimage")).isEmpty)
        #expect(problems("services:\n  web:\n    build:\n      - .\n") == [.wrongType])
        #expect(problems(file("context: .", "dockerfile: Dockerfile", "dockerfile_inline: FROM alpine"))
            == [.dockerfileAndInline])
        #expect(problems("services:\n  web:\n    image: nginx\n") == [])
        #expect(checker.problems(in: "not compose") == nil)
        #expect(BuildProblem.allCases.filter(\.refusedByConfig).count == 4)
    }

    @Test func crossProblemsAgainstTheDockerfile() throws {
        let dockerfile = """
        # syntax=docker/dockerfile:1
        ARG BASE=alpine:3.20
        FROM $BASE AS base
        ARG VERSION
        ENV MODE=prod OTHER=x
        ENV LEGACY value
        FROM base AS Dev
        RUN echo "$VERSION ${NODE_ENV} $HTTP_PROXY $MODE $HOME $1" \\
            && echo ${API_URL:-none}
        """
        let summary = DockerfileSummary(dockerfile)
        #expect(summary.args == ["BASE", "VERSION"])
        #expect(summary.envs == ["MODE", "OTHER", "LEGACY"])
        #expect(summary.stages == ["base", "dev"])
        #expect(summary.runVariables == ["VERSION", "NODE_ENV", "HTTP_PROXY", "MODE", "HOME", "API_URL"])
        let compose = """
        services:
          web:
            build:
              context: .
              target: prod
              args:
                VERSION: "1"
                GIT_SHA:
                HTTP_PROXY: http://proxy:3128
            environment:
              - NODE_ENV=production
              - MODE=dev
        """
        let found = try #require(checker.problems(in: compose, dockerfile: dockerfile))
        #expect(found.map(\.problem) == [.argNotDeclared, .runtimeValueInBuild, .targetNotFound])
        #expect(found.map(\.detail) == ["GIT_SHA", "NODE_ENV", "prod"])
        #expect(found[0].isCaution && found[1].isCaution && !found[2].isCaution)
        let fixed = compose.replacingOccurrences(of: "target: prod", with: "target: DEV")
        #expect(problems(fixed, dockerfile: dockerfile) == [.argNotDeclared, .runtimeValueInBuild])
        let project = try #require(BuildProject.read(compose))
        #expect(project.service(named: "web")?.bareArgs == ["GIT_SHA"])
        #expect(project.service(named: "web")?.environment == ["NODE_ENV", "MODE"])
        #expect(project.service(named: "db") == nil)
        let two = compose + "\n  db:\n    build: ./db\n"
        #expect(problems(two, dockerfile: dockerfile).isEmpty)
    }

    @Test func dockerfileShapes() {
        #expect(DockerfileSummary.looksLikeDockerfile("FROM alpine\nRUN true"))
        #expect(DockerfileSummary.looksLikeDockerfile("# comment\n\nARG V\nFROM alpine:$V"))
        #expect(!DockerfileSummary.looksLikeDockerfile("ARG V"))
        #expect(!DockerfileSummary.looksLikeDockerfile("services:\n  web: {}"))
        #expect(DockerfileSummary.instructions("RUN a \\\n  b \\") == ["RUN a  b  "])
        #expect(DockerfileSummary("FROM alpine\n\nENV\nRUN echo $").runVariables.isEmpty)
        #expect(BuildSectionReader.keys(.scalar("x")).isEmpty)
        #expect(BuildSectionReader.bareArgs(.scalar("x")).isEmpty)
        #expect(DockerfileSummary("FROM a\nRUN export X=1 && Y=2 make $X $Y $Z").runVariables == ["Z"])
        let partial = DockerfileSummary("FROM a AS build\nRUN make").merging(DockerfileSummary("FROM b AS prod\nARG V"))
        #expect(partial.stages == ["build", "prod"] && partial.args == ["V"])
        #expect(DockerfileSummary("FROM a").provides("BUILDKIT_INLINE_CACHE"))
        #expect(DockerfileSummary("FROM a").provides("SOURCE_DATE_EPOCH"))
    }

    @Test func answerFilesAgainstTheQuestion() {
        let dockerfile = "```dockerfile\nFROM alpine:3.20 AS base\nRUN echo $NODE_ENV\n```"
        let compose = "```yaml\nservices:\n  web:\n    build: .\n    environment:\n      NODE_ENV: production\n```"
        let report = checker.check("Use this docker compose file:\n" + compose + "\nand this:\n" + dockerfile)
        #expect(report.findings.map(\.claim.kind).count == 1)
        #expect(report.verdict == .caution)
        let partial = "```dockerfile\nFROM node AS base\nRUN make\n```"
        let staged = "```yaml\nservices:\n  web:\n    build:\n      context: .\n      target: prod\n```"
        #expect(checker.check("Docker compose build:\n" + staged + "\n" + partial,
                              context: "Mine:\n```dockerfile\nFROM node AS prod\n```").flagged.isEmpty)
        let quoted = checker.check("Your files:\n" + compose + "\n" + dockerfile + "\nThe build sees it empty.",
                                   context: "Why is it empty in the build?\n" + compose + "\n" + dockerfile)
        #expect(quoted.flagged.isEmpty)
        let twoDockerfiles = checker.check("Compose build:\n" + compose + "\n" + dockerfile + "\n" + dockerfile)
        #expect(twoDockerfiles.flagged.isEmpty)
        #expect(checker.check("docker compose build:\n```yaml\nservices:\n  web:\n    build:\n      contxt: .\n```")
            .corrections.first?.contains("Additional property contxt") == true)
    }

    @Test func wordingForEveryProblem() {
        let lines = BuildProblem.allCases.map { problem in
            Wording.problem(BuildProblemFinding(problem: problem, subject: "web", line: 3, detail: "image"))
        } + [Wording.problem(BuildProblemFinding(problem: .wrongType, subject: "web", line: 3, detail: "build")),
             Wording.problem(BuildProblemFinding(problem: .unknownBuildKey, subject: "web", line: 3, detail: "contxt"))]
        #expect(lines.allSatisfy { !$0.isEmpty })
        #expect(lines[0].contains("belongs on the service") && !lines.last!.contains("belongs on the service"))
    }
}
