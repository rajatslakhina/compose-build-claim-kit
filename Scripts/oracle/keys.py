import os, subprocess, tempfile, shutil, json
keys = {"context": ".", "dockerfile": "Dockerfile", "dockerfile_inline": "'FROM alpine'", "args": "{A: '1'}", "ssh": "[default]",
 "labels": "{a: b}", "cache_from": "[x]", "cache_to": "[x]", "no_cache": "true", "additional_contexts": "{a: .}",
 "network": "host", "pull": "true", "target": "dev", "shm_size": "'1g'", "extra_hosts": "['a:1.2.3.4']", "isolation": "default",
 "privileged": "true", "secrets": "[s]", "tags": "['x:1']", "ulimits": "{nofile: 1024}", "platforms": "['linux/arm64']",
 "entitlements": "['network.host']", "image": "x", "environment": "{A: b}", "env_file": "a.env", "buildargs": "{A: b}",
 "build_args": "{A: b}", "arguments": "{A: b}", "file": "Dockerfile", "path": ".", "cache": "true", "dockerfile_path": "x",
 "provenance": "true", "sbom": "true", "x-foo": "1", "volumes": "[a]", "command": "x", "squash": "true", "pull_policy": "build"}
res = {}
for k, v in keys.items():
    w = tempfile.mkdtemp()
    y = f"services:\n  web:\n    build:\n      {k}: {v}\n" + ("" if k=="secrets" else "") + ("secrets:\n  s:\n    file: ./s.txt\n" if k=="secrets" else "")
    if k != "context": y = y.replace("    build:\n", "    build:\n      context: .\n") if k not in ("dockerfile_inline",) else y.replace("    build:\n", "    build:\n      context: .\n")
    open(os.path.join(w,"compose.yaml"),"w").write(y); open(os.path.join(w,"s.txt"),"w").write("x"); open(os.path.join(w,"Dockerfile"),"w").write("FROM alpine\n")
    p = subprocess.run("docker compose config -q", shell=True, cwd=w, capture_output=True, text=True, env={"PATH":os.environ["PATH"],"HOME":os.environ["HOME"]})
    res[k] = p.returncode
    print(k, p.returncode, p.stderr.strip()[-110:])
    shutil.rmtree(w)
json.dump(res, open("keys.json","w"))
