# Source this file. Point the lab at your two clusters.
#
# Agent Sandbox cluster: a kubeconfig file and a context in it.
# Substrate cluster: a context in your default kubeconfig.

export AS_KUBECONFIG="${AS_KUBECONFIG:-$HOME/.kube/config}"
export AS_CONTEXT="${AS_CONTEXT:-kind-agent-sandbox}"
export SUB_CONTEXT="${SUB_CONTEXT:-kind-ate}"

# How many times the timing steps repeat (the report shows the median).
export RUNS="${RUNS:-10}"

# The echo endpoint used for the credential step. It must echo request headers.
export ECHO_URL="${ECHO_URL:-https://httpbin.org/headers}"
export ECHO_HOST="${ECHO_HOST:-httpbin.org}"
