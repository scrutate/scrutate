#!/usr/bin/env bash
# The hash-pinned requirement files CI installs with `pip install --require-hashes -r`, written
# from the versions in python/constraints.txt for every platform and Python the jobs run (3.12 is
# the gate box's /usr/bin/python3). Run it after any change to python/constraints.txt.
#   tools/lock_python.sh
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p python/locks
lock() {
  local name=$1; shift
  printf '%s\n' "$@" | uv pip compile - -q --universal --python-version 3.12 --generate-hashes \
    -c python/constraints.txt --custom-compile-command tools/lock_python.sh -o "python/locks/$name.txt"
}
# python[test] (setuptools builds it in place with --no-build-isolation), maturin and ruff
lock lint numpy pytest pyyaml setuptools maturin ruff
lock wheel maturin pytest
lock pre-commit pre-commit
lock pipeline-runner bitbucket-pipeline-runner
