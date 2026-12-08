# Docker Compose build facts (measured 2026-12-08)

Docker Compose 2.32.4, Engine 27.4 on colima, `alpine:3.20`. Every build case ran twice: with the default builder
(BuildKit inside the daemon; `docker buildx` is not installed) and with the classic builder (`DOCKER_BUILDKIT=0`),
each in a fresh folder with a clean environment, `--no-cache`. Both builders agreed on every fact below unless a fact
says otherwise. Scripts: `build_cases.py` (30 cases) and `config_cases.py` (22 `docker compose config` cases).

## Build args and environment
1. A value under `build: args:` reaches the build: a `RUN` step after `ARG NAME` sees it. The running container does
   not see it (`docker compose run` prints it empty).
2. `ARG NAME` followed by `ENV NAME=$NAME` in the Dockerfile carries it into the running container.
3. Values under `environment:` reach the running container only; a `RUN` step during the build sees them empty.
4. Values from `env_file:` reach the running container only; a `RUN` step during the build sees them empty.
5. A key under `args:` that the Dockerfile never declares with `ARG` does not reach `RUN` steps (empty); the classic
   builder prints "[Warning] One or more build-args [X] were not consumed". Exception: the predefined proxy args
   (`HTTP_PROXY`, `HTTPS_PROXY`, `NO_PROXY`, `FTP_PROXY`, `ALL_PROXY` and lowercase forms) reach `RUN` without `ARG`
   (and still not the running container).
6. `docker compose build --build-arg V=cli` overrides `V: file` under `args:` for that build.
7. An `args:` entry with no value (`- GIT_SHA` in list form, `GIT_SHA:` in map form) takes the value from the shell
   environment of `docker compose build`; if the shell does not set it, from the project's `.env` file; if neither
   sets it, the arg is left out and the Dockerfile's `ARG GIT_SHA=default` default applies. It is not passed as an
   empty string.
8. The `.env` file is not passed into the build by itself: with `V=x` in `.env` and `ARG V` in the Dockerfile but
   no `args:` entry, `RUN` sees `V` empty. `args: V: ${V}` (interpolation) does pass `.env`'s value.

## When images are built
9. `docker compose up` builds a service's image when it does not exist yet.
10. After the Dockerfile or a copied file changes, plain `docker compose up` reuses the existing image (the old code
    runs). `docker compose up --build` (or `docker compose build` first) rebuilds.
11. `docker compose restart` never builds: it restarts the existing containers with the old image.
12. With `pull_policy: build`, `docker compose up` rebuilds the image every time.

## Paths and context
13. `dockerfile:` is resolved relative to the build `context`, not to the compose file's folder: with
    `context: ./app` and `dockerfile: Dockerfile.dev`, a `Dockerfile.dev` next to the compose file is not found
    ("failed to read dockerfile" / "no such file or directory"); one in `app/` is used.
14. The Dockerfile itself may live outside the context: `context: ./app` with `dockerfile: ../docker/Dockerfile.dev`
    builds with both builders.
15. `COPY` cannot read files outside the build context. `COPY ../shared/x.txt /x.txt` with `context: ./app` and
    `shared/` next to `app/`: the classic builder stops ("forbidden path outside the build context"); BuildKit stops
    ("not found") - but if `app/shared/x.txt` also exists, BuildKit silently copies that file from inside the context
    instead. Either way, the file outside is never read. Moving the context up (`context: .`,
    `dockerfile: app/Dockerfile`, `COPY shared/x.txt ...`) works.

## Image names and stages
16. With both `image: myorg/api:dev` and `build: .`, `docker compose build` tags the built image `myorg/api:dev`.
17. Without `image:`, the built image is named `<project>-<service>` (`shop-api:latest`).
18. With both `image:` and `build:` and the image missing, `docker compose up` first tries to pull it, and builds it
    when the pull fails.
19. `target: dev` makes the image the `dev` stage of a multi-stage Dockerfile; without `target:` it is the last
    stage. A `target:` naming no stage stops the build: `target stage "nosuch" could not be found`.
    Stage names match without case: `target: DEV` built `AS dev`, `target: dev` built `AS Dev`, with both builders
    (`target_case.json`, added with 1.0.1).

## What `docker compose config` refuses (before anything is built)
20. An unknown key under `build:` (a typo such as `contxt:`): "Additional property contxt is not allowed". Keys
    `config` accepts under `build:`: `context`, `dockerfile`, `dockerfile_inline`, `args`, `ssh`, `labels`, `cache_from`,
    `cache_to`, `no_cache`, `additional_contexts`, `network`, `pull`, `target`, `shm_size`, `extra_hosts`, `isolation`,
    `privileged`, `secrets`, `tags`, `ulimits`, `platforms`, `entitlements`, and `x-` extensions. Service-level keys
    put under `build:` by mistake (`image`, `environment`, `env_file`, `pull_policy`, `volumes`, `command`) are refused
    the same way.
21. `args:` as one string (`args: VERSION=1`): "must be a mapping". An `args:` value that is itself a mapping is
    refused. A list (`- VERSION=1`) and a map (`VERSION: 1`) are both fine; numbers and booleans become strings.
22. `build:` as a list or a number: "must be a string". `target:` as a number, `cache_from:` as one string: refused.
23. `dockerfile:` and `dockerfile_inline:` together: refused (mutually exclusive).
24. `build: { dockerfile: Dockerfile }` with no `context:` is fine (context defaults to `.`). A `context:` folder
    that does not exist passes `config` (the build fails later). `pull_policy: build` without `build:` passes
    `config`.
