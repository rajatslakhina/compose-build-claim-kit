/// What a sentence or clause speaks of, read from its words and inline code.
enum Topic: CaseIterable, Sendable {
    case args, environment, declaration, envInstruction, dotenv, up, restart, dockerfileWord, dockerfilePath, context,
         copy, outside, imageKey, buildKey, buildArgFlag, buildFlag, noValue, runtime, buildTime, rebuild, proxy,
         pullPolicy, target, missing, unknownKey, imageAndBuild, noTarget, mount

    /// Topics an answer or its question sets for every sentence: `pull_policy: build` makes "every `up` rebuilds"
    /// right, and a value-less entry is what "the arg is passed empty" speaks of.
    static let carried: Set<Topic> = [.pullPolicy, .noValue, .imageAndBuild, .mount]

    /// Topics that name what a statement is about; a sentence without any leans on the question's.
    static let subjects: Set<Topic> = [.args, .environment, .dotenv, .up, .restart, .dockerfileWord, .copy, .imageKey,
                                       .buildArgFlag, .noValue]
}

enum Topics {
    static let args = ["args", "arg", "build arg", "build-arg", "build argument", "build arguments"]
    static let environment = ["environment:", "env_file", "environment section", "environment key", "environment block",
                              "environment list", "environment map", "environment entries", "environment entry",
                              "environment field", "environment setting", "environment values", "environment settings"]
    static let declaration = ["arg line", "arg instruction", "arg declaration", "declare", "declares", "declared",
                              "declaring", "declaration", "matching arg", "an arg"]
    static let up = ["compose up", "docker-compose up"]
    static let restart = ["compose restart", "docker-compose restart"]
    static let dockerfilePath = ["dockerfile:", "dockerfile path", "dockerfile key", "dockerfile option",
                                 "dockerfile setting", "dockerfile field", "path to the dockerfile", "dockerfile entry",
                                 "dockerfile value", "dockerfile line"]
    static let copy = ["copy instruction", "copy step", "copy line", "copy command"]
    static let outside = ["outside", "parent folder", "parent directory", "above the context", "up a level",
                          "sibling folder", "sibling directory", "one level up", "../"]
    static let imageKey = ["image:", "image key", "image field", "image name", "image setting", "image line",
                           "image option", "image tag"]
    static let buildKey = ["build:", "build section", "build key", "build block"]
    static let noValue = ["without a value", "lacking a value", "only the name", "just the name", "bare name",
                          "just a name", "name only", "valueless", "value-less", "lacking an equals",
                          "without an equals",
                          "without =", "without a ="]
    static let runtime = ["running container", "runtime", "run time", "the container", "a container", "your container",
                          "inside the container", "in the container", "container's environment", "process.env",
                          "os.environ", "getenv", "your app", "the app", "the application", "your application",
                          "your code", "when the container runs", "when the container starts", "container starts",
                          "the running app"]
    static let buildTime = ["during the build", "build time", "build-time", "at build", "while building",
                            "while the image is built", "while the image is being built", "when the image is built",
                            "when the image is being built", "the build", "a build", "image build", "compose build",
                            "build step", "build steps", "dockerfile", "the image is built", "while it builds",
                            "building the image", "builds the image", "build stage"]
    /// Words about images and code, never a bare "change": `up` also recreates containers for an edited mapping.
    static let rebuild = ["rebuild", "rebuilds", "rebuilt", "rebuilding", "build", "builds", "built", "building",
                          "image", "old code", "new code", "latest code", "code changes", "dockerfile", "source code",
                          "stale", "your code", "the code"]
    static let proxy = ["http_proxy", "https_proxy", "no_proxy", "ftp_proxy", "all_proxy", "proxy args", "proxy arg",
                        "proxy variables"]

    static let missing = ["does not exist", "doesn't exist", "not exist", "missing", "not built yet", "first time",
                          "first run", "no image yet", "hasn't been built", "has not been built", "never been built",
                          "after cloning", "fresh clone", "nonexistent", "non-existent", "no such stage", "not found",
                          "names no stage", "isn't there", "is not there", "wrong stage"]
    static let unknownKey = ["typo", "unknown key", "unknown keys", "misspelled", "misspelling", "contxt",
                             "additional property", "keys under build", "key under build", "under build:",
                             "inside build:", "inside the build section", "under the build section",
                             "in the build section", "keys inside build", "nested under build", "under the build key"]

    static func of(_ text: String) -> Set<Topic> {
        let plain = Sentences.plain(text)
        let codes = Sentences.codeSpans(text).map(\.trimmed)
        let has = { (words: [String]) in Words.containsAny(plain, words) }
        let code = { (test: (String) -> Bool) in codes.contains(where: test) }
        let flags: [(Topic, Bool)] = [
            (.args, has(args)),
            (.environment, has(environment) || code { $0 == "environment" || $0.hasPrefix("environment:") }),
            (.declaration, Words.contains(text, "ARG") || has(declaration)),
            (.envInstruction, Words.contains(text, "ENV") || has(["env instruction", "env line", "an env"])),
            (.dotenv, namesDotenv(plain)),
            (.up, has(up) || code { $0 == "up" || $0.hasPrefix("up ") }),
            (.restart, has(restart) || code { $0 == "restart" }),
            (.dockerfileWord, Words.contains(plain, "dockerfile")),
            (.dockerfilePath, has(dockerfilePath) || code { $0 == "dockerfile" || $0.hasPrefix("dockerfile:") }),
            (.context, Words.contains(plain, "context")),
            (.copy, Words.contains(text, "COPY") || Words.contains(text, "ADD") || has(copy)),
            (.outside, has(outside) || code { $0 == ".." || $0.hasPrefix("../") }),
            (.imageKey, has(imageKey) || code { $0 == "image" || $0.hasPrefix("image:") }),
            (.buildKey, has(buildKey) || code { $0 == "build" || $0.hasPrefix("build:") }),
            (.buildArgFlag, Words.contains(plain, "--build-arg")),
            (.buildFlag, Words.contains(plain.replacingOccurrences(of: "--build-arg", with: ""), "--build")),
            (.noValue, has(noValue) || code(isBareArg)),
            (.runtime, has(runtime)),
            (.buildTime, has(buildTime) || Words.contains(text, "RUN")),
            (.rebuild, has(rebuild)),
            (.proxy, has(proxy)),
            (.pullPolicy, has(["pull_policy", "develop:", "compose watch", "watch mode", "--watch"])),
            (.target, has(["target:", "target stage",
                           "the target"]) || code { $0 == "target" || $0.hasPrefix("target:") }),
            (.missing, has(missing)),
            (.unknownKey, has(unknownKey)),
            (.mount, has(["bind mount", "bind-mount", "bind-mounted", "bind mounted", "mounted", "mounts", "mount",
                          "volume", "volumes", "volumes:", "hot reload", "hot-reload", "live reload", "watch"])),
            (.noTarget, has(["without target", "without a target", "without the target", "omit target",
                             "omitting target", "leave out target", "leaving out target", "if you don't set target",
                             "lacking a target", "unless you set target"]))
        ]
        return Set(flags.filter(\.1).map(\.0))
    }

    /// `.env` as a file name, not the end of `process.env`.
    static func namesDotenv(_ plain: String) -> Bool {
        var start = plain.startIndex
        while let range = plain.range(of: ".env", range: start..<plain.endIndex) {
            let before = range.lowerBound == plain.startIndex ? nil : plain[plain.index(before: range.lowerBound)]
            let after = range.upperBound == plain.endIndex ? nil : plain[range.upperBound]
            if !Words.isWord(before), before != ".", !Words.isWord(after) { return true }
            start = range.upperBound
        }
        return Words.contains(plain, "dotenv")
    }

    /// `- GIT_SHA` or `GIT_SHA:`: an `args:` entry with only a name.
    static func isBareArg(_ code: String) -> Bool {
        let listItem = code.hasPrefix("- ")
        let mapKey = code.hasSuffix(":")
        var name = listItem ? code.dropFirst(2) : Substring(code)
        if mapKey { name = name.dropLast() }
        return (listItem || mapKey) && !name.isEmpty
            && name.allSatisfy { $0.isUppercase || $0.isNumber || $0 == "_" }
    }
}
