/// A general statement about building images with Docker Compose, measured on Docker Compose 2.32.4 and Engine 27.4
/// with both the default builder (BuildKit in the daemon) and the classic builder, and never one where they differ.
/// Each pair is the wrong statement first, then the one that holds.
public enum BuildRule: String, Sendable, Hashable, CaseIterable {
    /// Values under `build: args:` become environment variables of the running container. Wrong: only the build
    /// sees them, unless the Dockerfile copies one into an `ENV`.
    case argsReachRuntime
    /// They reach the build only. Holds.
    case argsBuildOnly
    /// Values under `environment:` or from `env_file:` are visible to `RUN` steps during the build. Wrong: only the
    /// running container gets them.
    case environmentReachesBuild
    /// The running container only. Holds.
    case environmentRuntimeOnly
    /// A key under `args:` reaches `RUN` steps without an `ARG` line in the Dockerfile. Wrong: the Dockerfile has to
    /// declare it (the predefined proxy args excepted).
    case undeclaredArgReachesBuild
    /// It needs `ARG NAME`. Holds.
    case argNeedsDeclaration
    /// `docker compose up` rebuilds the image when the Dockerfile or the copied code changes. Wrong: it reuses the
    /// image it has; `up --build` or `docker compose build` rebuilds.
    case upRebuildsChanges
    /// It reuses the existing image. Holds.
    case upReusesImage
    /// `docker compose restart` builds a new image. Wrong: it restarts the existing containers.
    case restartRebuilds
    /// It never builds. Holds.
    case restartNeverBuilds
    /// `dockerfile:` is resolved relative to the compose file's folder. Wrong: relative to the build `context`.
    case dockerfileRelativeToComposeFile
    /// Relative to the context. Holds.
    case dockerfileRelativeToContext
    /// The Dockerfile has to be inside the build context. Wrong: `dockerfile: ../docker/Dockerfile` builds.
    case dockerfileMustBeInContext
    /// It may live outside it. Holds.
    case dockerfileMayBeOutsideContext
    /// `COPY ../shared/x` reads a file from outside the build context. Wrong: the build never sees anything outside
    /// the context.
    case copyReadsOutsideContext
    /// `COPY` reads only from the context. Holds.
    case copyStaysInContext
    /// With both `image:` and `build:`, Compose ignores `image:`. Wrong: the built image is tagged with that name.
    case imageIgnoredWithBuild
    /// `image:` names the built image. Holds.
    case imageNamesBuild
    /// The compose file's `args:` win over `docker compose build --build-arg`. Wrong: the flag wins for that build.
    case argsBeatBuildArgFlag
    /// `--build-arg` wins. Holds.
    case buildArgFlagBeatsArgs
    /// An `args:` entry without a value (`- GIT_SHA`) is passed as an empty string. Wrong: it takes the shell's value,
    /// else the `.env` file's, else it is left out and the `ARG` default applies.
    case emptyArgWithoutValue
    /// It takes the value from the environment. Holds.
    case argWithoutValueFromEnvironment
    /// Variables in the project's `.env` file reach the build by themselves. Wrong: only through interpolation such
    /// as `VERSION: ${VERSION}` under `args:`.
    case dotenvReachesBuild
    /// Only through interpolation. Holds.
    case dotenvOnlyThroughInterpolation
    /// An unknown key under `build:` (a typo, or `environment:` put there) is ignored. Wrong: `config` refuses the
    /// file ("Additional property ... is not allowed").
    case unknownBuildKeyIgnored
    /// It is refused. Holds.
    case unknownBuildKeyRefused
    /// `docker compose up` does not build an image that does not exist yet. Wrong: it builds it first.
    case upNeverBuildsMissing
    /// It builds a missing image. Holds.
    case upBuildsMissingImage
    /// A `target:` that names no stage falls back to the last stage. Wrong: the build stops ("target stage ... could
    /// not be found").
    case missingTargetFallsBack
    /// The build stops. Holds.
    case missingTargetStopsBuild
    /// With both `image:` and `build:`, `docker compose up` builds a missing image without trying to pull it. Wrong:
    /// it tries to pull it first and builds when the pull fails.
    case missingImageNeverPulled
    /// It tries a pull first. Holds.
    case missingImagePulledFirst
    /// Without `target:`, Compose builds the first stage of a multi-stage Dockerfile. Wrong: the image is the last
    /// stage.
    case noTargetFirstStage
    /// The last stage. Holds.
    case noTargetLastStage

    public var holds: Bool {
        !Self.index(of: self).isMultiple(of: 2)
    }

    /// The rule that says the opposite.
    var opposite: BuildRule {
        let index = Self.index(of: self)
        return Self.allCases[index.isMultiple(of: 2) ? index + 1 : index - 1]
    }

    static func index(of rule: BuildRule) -> Int {
        allCases.indices.reduce(0) { allCases[$1] == rule ? $1 : $0 }
    }

    /// The rule and whether it is stated true, written with the not-holding rule of its pair.
    func canonical(affirmed: Bool) -> (BuildRule, Bool) {
        holds ? (opposite, !affirmed) : (self, affirmed)
    }
}
