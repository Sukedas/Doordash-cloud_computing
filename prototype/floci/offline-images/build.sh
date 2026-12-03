#!/usr/bin/env bash
# Builds local stand-ins for the two images Floci pulls at run time, for machines that cannot reach
# Docker Hub (postgres:16-alpine) or Amazon ECR Public (public.ecr.aws/lambda/python:3.12).
# This is how the Floci run documented in delivery_4/evidence/floci/ was produced (sandbox without
# registry access). On a normal workstation you do NOT need it: Floci pulls the official images.
# Requires: Linux, root, docker, debootstrap, python3 + pip, curl.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
WORK="${WORK:-/tmp/floci-offline}"
mkdir -p "$WORK"

if ! docker image inspect local/noble:base >/dev/null 2>&1; then
  echo "==> Ubuntu 24.04 base image (debootstrap)"
  debootstrap --variant=minbase noble "$WORK/rootfs" http://archive.ubuntu.com/ubuntu
  tar -C "$WORK/rootfs" -c . | docker import - local/noble:base
fi

echo "==> Lambda Python 3.12 runtime (awslambdaric + Runtime Interface Emulator)"
L="$WORK/lambda"; rm -rf "$L"; cp -r "$HERE/lambda-python312" "$L"
python3 -m pip install --quiet --target "$L/runtime" --platform manylinux2014_x86_64 \
  --python-version 3.12 --only-binary=:all: awslambdaric boto3
curl -fsSL -o "$L/aws-lambda-rie" \
  https://github.com/aws/aws-lambda-runtime-interface-emulator/releases/latest/download/aws-lambda-rie
docker build -q -t public.ecr.aws/lambda/python:3.12 "$L"

echo "==> PostgreSQL 16 with TLS on (RDS-like)"
docker build -q -t postgres:16-alpine "$HERE/postgres16"
echo "Done: images tagged with the names Floci expects."
