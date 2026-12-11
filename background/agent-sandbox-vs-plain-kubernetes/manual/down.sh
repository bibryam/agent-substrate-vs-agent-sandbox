#!/usr/bin/env bash
cd "$(dirname "$0")" && kind delete cluster --name sandbox-manual && rm -f kubeconfig
