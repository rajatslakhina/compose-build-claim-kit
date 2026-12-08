"""`docker compose config` on build sections: which ones Compose 2.32.4 refuses before building."""
import json, os, subprocess, tempfile, shutil

CASES = {
    "typo-key": "services:\n  web:\n    build:\n      contxt: .\n",
    "args-string": "services:\n  web:\n    build:\n      context: .\n      args: VERSION=1\n",
    "args-list": "services:\n  web:\n    build:\n      context: .\n      args:\n        - VERSION=1\n",
    "args-map-number": "services:\n  web:\n    build:\n      context: .\n      args:\n        VERSION: 1\n",
    "args-nested-map": "services:\n  web:\n    build:\n      context: .\n      args:\n        OPTS:\n          a: 1\n",
    "no-context": "services:\n  web:\n    build:\n      dockerfile: Dockerfile\n",
    "dockerfile-and-inline": "services:\n  web:\n    build:\n      context: .\n      dockerfile: Dockerfile\n      dockerfile_inline: |\n        FROM alpine\n",
    "target-number": "services:\n  web:\n    build:\n      context: .\n      target: 1\n",
    "build-list": "services:\n  web:\n    build:\n      - .\n",
    "build-empty-string": "services:\n  web:\n    build: \"\"\n",
    "cache-from-string": "services:\n  web:\n    build:\n      context: .\n      cache_from: myimage\n",
    "pull-policy-build-no-build": "services:\n  web:\n    image: alpine\n    pull_policy: build\n",
    "context-missing-dir": "services:\n  web:\n    build: ./nosuchdir\n",
    "dockerfile-absolute": "services:\n  web:\n    build:\n      context: .\n      dockerfile: /tmp/Dockerfile\n",
    "no-image-no-build": "services:\n  web:\n    command: echo hi\n",
    "args-list-no-value": "services:\n  web:\n    build:\n      context: .\n      args:\n        - VERSION\n",
    "args-map-null": "services:\n  web:\n    build:\n      context: .\n      args:\n        VERSION:\n",
    "build-and-image": "services:\n  web:\n    image: myorg/web:1\n    build: .\n",
    "args-list-bad-item": "services:\n  web:\n    build:\n      context: .\n      args:\n        - {VERSION: 1}\n",
    "args-bool": "services:\n  web:\n    build:\n      context: .\n      args:\n        DEBUG: true\n",
    "args-list-dup": "services:\n  web:\n    build:\n      context: .\n      args:\n        - V=1\n        - V=2\n",
    "build-number": "services:\n  web:\n    build: 1\n",
}

results = {}
for name, yaml in CASES.items():
    work = tempfile.mkdtemp(prefix="cbkc-")
    try:
        with open(os.path.join(work, "compose.yaml"), "w") as h:
            h.write(yaml)
        with open(os.path.join(work, "Dockerfile"), "w") as h:
            h.write("FROM alpine:3.20\n")
        env = {"PATH": os.environ["PATH"], "HOME": os.environ["HOME"]}
        p = subprocess.run("docker compose config --format json", shell=True, cwd=work, env=env, capture_output=True, text=True)
        out = p.stdout
        build = None
        if p.returncode == 0:
            svc = json.loads(out)["services"]["web"]
            build = svc.get("build")
        results[name] = {"exit": p.returncode, "error": p.stderr.strip()[-300:], "build": build}
        print(name, p.returncode, (p.stderr.strip()[-160:] if p.returncode else json.dumps(build))[:200])
    finally:
        shutil.rmtree(work, ignore_errors=True)
json.dump(results, open("config.json", "w"), indent=1)
