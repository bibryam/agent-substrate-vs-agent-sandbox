#!/usr/bin/env bash
cd "$(dirname "$0")" && kind delete cluster --name sandbox-hello && rm -f kubeconfig
