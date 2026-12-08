import Foundation
import Testing
@testable import ComposeBuildClaimKit

/// The reader against `docker compose config` on Docker Compose 2.32.4 (`Scripts/oracle/config_cases.py`): every
/// case the reader models refuses exactly when compose did.
struct ParityTests {
    struct Outcome: Decodable {
        let exit: Int
    }

    /// Cases the reader does not model, and why: YAML scalar types are not kept (`target: 1`, `build: 1`), and a
    /// service without `build:` is not a build question.
    static let notModelled: Set<String> = ["target-number", "build-number", "no-image-no-build"]

    static let files: [String: String] = [
        "typo-key": "contxt: .", "args-string": "context: .\nargs: VERSION=1",
        "args-list": "context: .\nargs:\n  - VERSION=1", "args-map-number": "context: .\nargs:\n  VERSION: 1",
        "args-nested-map": "context: .\nargs:\n  OPTS:\n    a: 1", "no-context": "dockerfile: Dockerfile",
        "dockerfile-and-inline": "context: .\ndockerfile: Dockerfile\ndockerfile_inline: |\n  FROM alpine",
        "cache-from-string": "context: .\ncache_from: myimage", "context-missing-dir": "context: ./nosuchdir",
        "dockerfile-absolute": "context: .\ndockerfile: /tmp/Dockerfile",
        "args-list-no-value": "context: .\nargs:\n  - VERSION", "args-map-null": "context: .\nargs:\n  VERSION:",
        "args-list-bad-item": "context: .\nargs:\n  - {VERSION: 1}", "args-bool": "context: .\nargs:\n  DEBUG: true",
        "args-list-dup": "context: .\nargs:\n  - V=1\n  - V=2"
    ]

    @Test func configCases() throws {
        let url = try #require(Bundle.module.url(forResource: "config", withExtension: "json", subdirectory: "Oracle"))
        let outcomes = try JSONDecoder().decode([String: Outcome].self, from: Data(contentsOf: url))
        var checked = 0
        for (name, outcome) in outcomes where !Self.notModelled.contains(name) {
            let yaml: String
            switch name {
            case "build-list": yaml = "services:\n  web:\n    build:\n      - .\n"
            case "build-empty-string": yaml = "services:\n  web:\n    build: \"\"\n"
            case "pull-policy-build-no-build": yaml = "services:\n  web:\n    image: alpine\n    pull_policy: build\n"
            case "build-and-image": yaml = "services:\n  web:\n    image: myorg/web:1\n    build: .\n"
            default:
                let body = try #require(Self.files[name], "\(name)")
                yaml = file(body.components(separatedBy: "\n").joined(separator: "\n      "))
            }
            let refused = problems(yaml).contains { $0.refusedByConfig }
            #expect(refused == (outcome.exit != 0), "\(name)")
            checked += 1
        }
        #expect(checked == 19)
    }

    @Test func buildKeys() throws {
        let url = try #require(Bundle.module.url(forResource: "keys", withExtension: "json", subdirectory: "Oracle"))
        let outcomes = try JSONDecoder().decode([String: Int].self, from: Data(contentsOf: url))
        for (key, exit) in outcomes {
            let refused = problems(file("context: .", "\(key): x")).contains(.unknownBuildKey)
            #expect(refused == (exit != 0), "\(key)")
        }
    }
}
