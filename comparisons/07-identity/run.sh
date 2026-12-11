#!/usr/bin/env bash
# Who is this agent, to the systems it calls? Is the identity per pod or per agent?
source "$(dirname "$0")/../../lib/lib.sh"

title "7. Identity: the pod's service account vs an identity per actor"

side "Agent Sandbox: two sandboxes claimed from the same template"
as_py identity

side "Substrate: two actors, each asks the gateway for an actor JWT"
jwt_claims() { python3 -c '
import base64, json, sys
body = json.load(sys.stdin).get("body", "")
line = next((l for l in body.splitlines() if "Authorization" in l), "")
tok = line.split("Bearer ")[-1].strip().strip("\",")
try:
    pad = tok.split(".")[1]; pad += "=" * (-len(pad) % 4)
    c = json.loads(base64.urlsafe_b64decode(pad))
    print("iss=%s  sub=%s  aud=%s  lifetime=%ss" % (c.get("iss"), c.get("sub"), c.get("aud"), c.get("exp", 0) - c.get("iat", 0)))
except Exception as e:
    print("no JWT in the echoed header:", line[:100] or body[:100], e)
'; }
port=18700
for a in id1 id2; do
  ate create actor "$a" -a lab --template probe-memory >/dev/null
  cat <<YAML | { [ "$a" = id1 ] && tee /dev/stderr || cat; } | ate create egress-policy "$a" -a lab -f - >/dev/null
rules:
- https:
    hostnames: ["$ECHO_HOST"]
    effects:
      replaceHeaders:
      - header: Authorization
        prefix: "Bearer "
        actorJwt:
          audiences: ["https://$ECHO_HOST"]
          expirationSeconds: 300
YAML
  port=$((port + 1)); proxy "$a" "$port"
  out=$(probe "$port" /fetch "{\"url\":\"$ECHO_URL\",\"headers\":{\"Authorization\":\"Bearer placeholder\"}}")
  echo "  $a on $(actor_state "$a" | awk '{print $2}'): $ECHO_HOST received a JWT with $(echo "$out" | jwt_claims)"
done
echo "  the actor's own environment: $(curl -s 'localhost:18701/env?prefix=ATE') $(curl -s 'localhost:18701/env?prefix=KUBERNETES')"

stop_proxies
for a in id1 id2; do ate delete actor "$a" -a lab >/dev/null; done
