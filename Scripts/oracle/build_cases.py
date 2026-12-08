"""Oracle for ComposeBuildClaimKit: runs each case under the default builder (BuildKit in the daemon) and the classic
builder (DOCKER_BUILDKIT=0), in a fresh temp dir with a clean environment, and records every step's exit code and
output. Every case cleans up its containers and images in a finally block."""
import json, os, subprocess, sys, tempfile, shutil

DF = "FROM alpine:3.20\n"
CASES = []

def case(name, files, steps, shell=None):
    CASES.append({"name": name, "files": files, "steps": steps, "shell": shell or {}})

SHOW = 'CMD sh -c \'cat /b.txt 2>/dev/null; echo "RUNTIME GREETING=[$GREETING] APP_MODE=[$APP_MODE] EF=[$EF] X=[$X] V=[$V] GIT_SHA=[$GIT_SHA] HTTP_PROXY=[$HTTP_PROXY]"\'\n'
RUN = 'RUN echo "BUILD GREETING=[$GREETING] APP_MODE=[$APP_MODE] EF=[$EF] X=[$X] V=[$V] GIT_SHA=[$GIT_SHA] HTTP_PROXY=[$HTTP_PROXY]" > /b.txt\n'
RUNSTEP = ["docker compose build --no-cache", "docker compose run --rm web"]

case("args-build-only", {"Dockerfile": DF + "ARG GREETING\n" + RUN + SHOW,
     "compose.yaml": "services:\n  web:\n    build:\n      context: .\n      args:\n        GREETING: hello\n"}, RUNSTEP)
case("arg-into-env", {"Dockerfile": DF + "ARG GREETING\nENV GREETING=$GREETING\n" + RUN + SHOW,
     "compose.yaml": "services:\n  web:\n    build:\n      context: .\n      args:\n        GREETING: hello\n"}, RUNSTEP)
case("environment-runtime-only", {"Dockerfile": DF + RUN + SHOW,
     "compose.yaml": "services:\n  web:\n    build: .\n    environment:\n      APP_MODE: prod\n"}, RUNSTEP)
case("env-file-runtime-only", {"Dockerfile": DF + RUN + SHOW, "app.env": "EF=1\n",
     "compose.yaml": "services:\n  web:\n    build: .\n    env_file: app.env\n"}, RUNSTEP)
case("arg-without-declaration", {"Dockerfile": DF + RUN + SHOW,
     "compose.yaml": "services:\n  web:\n    build:\n      context: .\n      args:\n        X: one\n"}, RUNSTEP)
case("proxy-arg-without-declaration", {"Dockerfile": DF + RUN + SHOW,
     "compose.yaml": "services:\n  web:\n    build:\n      context: .\n      args:\n        HTTP_PROXY: http://proxy.invalid:3128\n"}, RUNSTEP)
case("build-arg-cli-overrides", {"Dockerfile": DF + "ARG V\n" + RUN + SHOW,
     "compose.yaml": "services:\n  web:\n    build:\n      context: .\n      args:\n        V: file\n"},
     ["docker compose build --no-cache --build-arg V=cli", "docker compose run --rm web"])
for label, shell, envfile in [("shell", {"GIT_SHA": "fromshell"}, None), ("dotenv", {}, "GIT_SHA=fromdotenv\n"),
                              ("neither", {}, None)]:
    for form, args in [("list", "        - GIT_SHA\n"), ("map", "        GIT_SHA:\n")]:
        files = {"Dockerfile": DF + "ARG GIT_SHA=dfdefault\n" + RUN + SHOW,
                 "compose.yaml": "services:\n  web:\n    build:\n      context: .\n      args:\n" + args}
        if envfile:
            files[".env"] = envfile
        case(f"novalue-{form}-{label}", files, RUNSTEP, shell)
case("dotenv-not-in-build", {"Dockerfile": DF + "ARG V\n" + RUN + SHOW, ".env": "V=fromdotenv\n",
     "compose.yaml": "services:\n  web:\n    build: .\n"}, RUNSTEP)
case("dotenv-interpolated-arg", {"Dockerfile": DF + "ARG V\n" + RUN + SHOW, ".env": "V=fromdotenv\n",
     "compose.yaml": "services:\n  web:\n    build:\n      context: .\n      args:\n        V: ${V}\n"}, RUNSTEP)
STALE = {"Dockerfile": DF + "COPY msg.txt /msg.txt\nCMD cat /msg.txt\n", "msg.txt": "v1\n",
         "compose.yaml": "services:\n  web:\n    build: .\n"}
case("up-reuses-image", STALE, ["docker compose up", "echo v2 > msg.txt", "docker compose up",
     "docker compose restart web", "docker compose logs --no-log-prefix web", "docker compose up --build"])
case("up-builds-missing", STALE, ["docker image ls --format '{{.Repository}}' | grep -c -- '-web$' || true",
     "docker compose up", "docker image ls --format '{{.Repository}}:{{.Tag}}' | grep -- '-web' || true"])
PULLB = dict(STALE)
PULLB["compose.yaml"] = "services:\n  web:\n    build: .\n    pull_policy: build\n"
case("pull-policy-build", PULLB, ["docker compose up", "echo v2 > msg.txt", "docker compose up"])
case("dockerfile-relative-to-context", {"app/Dockerfile.dev": DF + "CMD echo from-app-folder\n",
     "compose.yaml": "services:\n  web:\n    build:\n      context: ./app\n      dockerfile: Dockerfile.dev\n"},
     ["docker compose build --no-cache", "docker compose run --rm web"])
case("dockerfile-next-to-compose-only", {"Dockerfile.dev": DF + "CMD echo from-compose-folder\n", "app/keep.txt": "k\n",
     "compose.yaml": "services:\n  web:\n    build:\n      context: ./app\n      dockerfile: Dockerfile.dev\n"},
     ["docker compose build --no-cache"])
case("dockerfile-parent-path", {"docker/Dockerfile.dev": DF + "CMD echo from-docker-folder\n", "app/keep.txt": "k\n",
     "compose.yaml": "services:\n  web:\n    build:\n      context: ./app\n      dockerfile: ../docker/Dockerfile.dev\n"},
     ["docker compose build --no-cache", "docker compose run --rm web"])
case("copy-outside-context", {"app/Dockerfile": DF + "COPY ../shared/x.txt /x.txt\nCMD cat /x.txt\n",
     "shared/x.txt": "outside\n", "compose.yaml": "services:\n  web:\n    build: ./app\n"},
     ["docker compose build --no-cache", "docker compose run --rm web"])
case("copy-outside-context-shadowed", {"app/Dockerfile": DF + "COPY ../shared/x.txt /x.txt\nCMD cat /x.txt\n",
     "shared/x.txt": "outside\n", "app/shared/x.txt": "inside\n", "compose.yaml": "services:\n  web:\n    build: ./app\n"},
     ["docker compose build --no-cache", "docker compose run --rm web"])
case("copy-after-context-moved-up", {"app/Dockerfile": DF + "COPY shared/x.txt /x.txt\nCMD cat /x.txt\n",
     "shared/x.txt": "outside\n",
     "compose.yaml": "services:\n  web:\n    build:\n      context: .\n      dockerfile: app/Dockerfile\n"},
     ["docker compose build --no-cache", "docker compose run --rm web"])
case("image-and-build-tag", {"Dockerfile": DF + "CMD echo tagged\n",
     "compose.yaml": "services:\n  web:\n    image: cbk-oracle/api:dev\n    build: .\n"},
     ["docker compose build --no-cache", "docker image ls cbk-oracle/api --format '{{.Repository}}:{{.Tag}}'"])
case("default-image-name", {"Dockerfile": DF + "CMD echo named\n", "compose.yaml": "name: cbkname\nservices:\n  api:\n    build: .\n"},
     ["docker compose build --no-cache", "docker image ls --format '{{.Repository}}:{{.Tag}}' | grep cbkname"])
case("image-and-build-missing-up", {"Dockerfile": DF + "CMD echo built-not-pulled\n",
     "compose.yaml": "services:\n  web:\n    image: localhost:5999/cbk/missing:1\n    build: .\n"},
     ["docker compose up"])
MULTI = (DF + "RUN echo base > /stage.txt\nFROM alpine:3.20 AS dev\nRUN echo dev > /stage.txt\n"
         "FROM alpine:3.20 AS prod\nRUN echo prod > /stage.txt\nCMD cat /stage.txt\n")
case("target-stage", {"Dockerfile": MULTI.replace("FROM alpine:3.20\n", "FROM alpine:3.20 AS base\n", 1),
     "compose.yaml": "services:\n  web:\n    build:\n      context: .\n      target: dev\n"},
     ["docker compose build --no-cache", "docker compose run --rm web cat /stage.txt"])
case("no-target-last-stage", {"Dockerfile": MULTI.replace("FROM alpine:3.20\n", "FROM alpine:3.20 AS base\n", 1),
     "compose.yaml": "services:\n  web:\n    build: .\n"},
     ["docker compose build --no-cache", "docker compose run --rm web cat /stage.txt"])
case("target-missing-stage", {"Dockerfile": DF + "CMD echo x\n",
     "compose.yaml": "services:\n  web:\n    build:\n      context: .\n      target: nosuch\n"},
     ["docker compose build --no-cache"])

def run(case, classic):
    work = tempfile.mkdtemp(prefix="cbk-")
    project = "cbk" + str(abs(hash(case["name"] + str(classic))) % 100000)
    env = {"PATH": os.environ["PATH"], "HOME": os.environ["HOME"], "COMPOSE_PROJECT_NAME": project}
    env.update(case["shell"])
    if classic:
        env["DOCKER_BUILDKIT"] = "0"
    out = []
    try:
        for path, content in case["files"].items():
            full = os.path.join(work, path)
            os.makedirs(os.path.dirname(full), exist_ok=True)
            with open(full, "w") as handle:
                handle.write(content)
        if "name: cbkname" in case["files"].get("compose.yaml", ""):
            env.pop("COMPOSE_PROJECT_NAME")
        for step in case["steps"]:
            proc = subprocess.run(step, shell=True, cwd=work, env=env, capture_output=True, text=True, timeout=180)
            text = (proc.stdout + proc.stderr).strip().splitlines()
            keep = [l for l in text if not l.startswith("#") or "ERROR" in l or "error" in l.lower()]
            out.append({"step": step, "exit": proc.returncode, "output": keep[-12:]})
    finally:
        subprocess.run("docker compose down --rmi all -v --remove-orphans", shell=True, cwd=work, env=env,
                       capture_output=True)
        subprocess.run("docker image rm -f cbk-oracle/api:dev cbkname-api localhost:5999/cbk/missing:1", shell=True,
                       capture_output=True)
        shutil.rmtree(work, ignore_errors=True)
    return out

if __name__ == "__main__":
    only = sys.argv[1:]
    results = []
    for c in CASES:
        if only and c["name"] not in only:
            continue
        for classic in (False, True):
            results.append({"case": c["name"], "builder": "classic" if classic else "default", "steps": run(c, classic)})
            print(c["name"], "classic" if classic else "default", [s["exit"] for s in results[-1]["steps"]], flush=True)
    with open(os.environ.get("OUT", "build.json"), "w") as handle:
        json.dump(results, handle, indent=1)
