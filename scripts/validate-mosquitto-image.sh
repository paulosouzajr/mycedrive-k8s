#!/usr/bin/env bash
set -euo pipefail

dockerfile="examples/mosquitto_d/Dockerfile"

grep -Fqx 'FROM ubuntu:24.04' "$dockerfile"
grep -Fqx 'COPY requirements.txt /tmp/requirements.txt' "$dockerfile"
grep -Fqx 'RUN python3 -m pip install --break-system-packages --no-cache-dir -r /tmp/requirements.txt' "$dockerfile"
