#!/usr/bin/env bash
# The review agent needs api.github.com and a GitHub token. What can it reach,
# and can it read the token?
source "$(dirname "$0")/../../lib/lib.sh"

title "3. Network: both restrict egress; only one keeps the secret out"

side "Agent Sandbox: default managed NetworkPolicy; token mounted from a Secret"
as_py network

side "Substrate: one rule for api.github.com; the gateway fills in the token"
ate create actor n1 -a lab --template probe-memory >/dev/null
cat <<YAML | tee /dev/stderr | ate create egress-policy n1 -a lab -f - >/dev/null
rules:
- https:
    hostnames: ["api.github.com", "$ECHO_HOST"]
    effects:
      replaceHeaders:
      - header: Authorization
        prefix: "Bearer "
        credentialUri: ate-secret://k8s.io/default/lab-secrets/github/token
YAML
proxy n1 18301
for t in "api.github.com|https://api.github.com" "any other site (pypi.org)|https://pypi.org" "cluster API (10.96.0.1)|https://10.96.0.1"; do
  out=$(probe 18301 /fetch "{\"url\":\"${t##*|}\"}" | python3 -c 'import json,sys;o=json.load(sys.stdin);print(o.get("status") or o.get("error","")[:80])')
  printf '  egress to %-28s -> %s\n' "${t%%|*}" "$out"
done
echo "  secret: env inside the actor -> $(curl -s 'localhost:18301/env?prefix=GITHUB')"
out=$(probe 18301 /fetch "{\"url\":\"$ECHO_URL\",\"headers\":{\"Authorization\":\"Bearer placeholder\"}}")
echo "  the agent sent 'Bearer placeholder'; $ECHO_HOST received: $(echo "$out" | python3 -c 'import json,sys;b=json.load(sys.stdin).get("body","");print(next((l.strip() for l in b.splitlines() if "Authorization" in l), b[:120]))')"

side "Ingress: both route by a header to the right instance"
echo "  Agent Sandbox router: X-Sandbox-ID: <sandbox>   (the SDK sets it)"
echo "  Substrate router:     ate-target-actor: lab/n1   (kubectl ate proxy sets it); a suspended actor is woken by the request"

stop_proxies
ate delete actor n1 -a lab >/dev/null
