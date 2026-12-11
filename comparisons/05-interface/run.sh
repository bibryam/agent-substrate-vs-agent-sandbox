#!/usr/bin/env bash
# How does your code tell the agent to do something?
source "$(dirname "$0")/../../lib/lib.sh"

title "5. Developer interface: an SDK with exec and files vs HTTP to your own image"

side "Agent Sandbox: the SDK's Hello World"
cat <<'PY'
sandbox = client.create_sandbox(warmpool="probe-pool", namespace="lab")
sandbox.files.write("hello.py", 'print("hello world")\n')
result = sandbox.commands.run("python3 hello.py")
PY
as_py interface

side "Substrate: no exec or file API; you send HTTP to whatever your image serves"
ate create actor h1 -a lab --template probe-memory >/dev/null
proxy h1 18601
echo '$ curl -X POST localhost:18601/count      (kubectl ate proxy -> router -> actor)'
probe 18601 /count; echo
echo
echo "kubectl ate has no exec verb:"
kubectl ate --help 2>/dev/null | sed -n '/Available Commands/,/^$/p' | grep -E '^\s+[a-z]' | awk '{print "  " $1}' | tr '\n' ' '; echo
stop_proxies
ate delete actor h1 -a lab >/dev/null
