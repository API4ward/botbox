#!/bin/bash
# Runs at import and with ./box check; exit code 0 means that it works. Here: does the service know the price of apples? It has just started, so wait a few seconds.
set -euo pipefail
curl -fsS --retry 20 --retry-delay 1 --retry-connrefused http://127.0.0.1:8900/prices | grep apple
