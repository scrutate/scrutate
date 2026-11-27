#!/usr/bin/env bash
# Reproducible build across two different build environments: slim Debian (the Rust image) and full
# Debian (a non-Rust image with rustup installed at the same paths), each a fresh container with the
# same source path. Both build with the toolchain pinned in rust-toolchain.toml, and link twice as
# release.yml does on Linux, the second time with the function order. The release binaries must
# have the same SHA-256.
#   tools/repro_docker.sh
set -euo pipefail
cd "$(dirname "$0")/.."
out=bench/results/platforms/repro
mkdir -p "$out"
rm -f "$out"/*.txt
build='
  set -eo pipefail
  export CARGO_HOME=/usr/local/cargo RUSTUP_HOME=/usr/local/rustup PATH=/usr/local/cargo/bin:$PATH
  if ! command -v rustup > /dev/null; then
    # rustup-init 1.29.3 for linux/arm64, checked against the SHA-256 static.rust-lang.org publishes beside it
    curl -sSf --retry 5 -o /tmp/rustup-init https://static.rust-lang.org/rustup/archive/1.29.3/aarch64-unknown-linux-gnu/rustup-init
    echo "9f608c142e0e38a78957d0661ba1dfaf0b6fb37184cfaa4b9a0aa57af6184282  /tmp/rustup-init" | sha256sum -c - > /dev/null
    chmod +x /tmp/rustup-init && /tmp/rustup-init -y -q --profile minimal --default-toolchain none > /dev/null
  fi
  mkdir -p /build && tar -C /src --exclude=./.claude --exclude=./target --exclude=./dist --exclude=.scrutate --exclude=./fuzz -cf - . | tar -C /build -xf -
  command -v python3 > /dev/null || { apt-get update -qq && apt-get install -y -qq --no-install-recommends python3 > /dev/null; }
  # two links as in release.yml: the second has the function order under the names of the first
  export SCRUTATE_LINUX_ORDER=/build/target/startup.order.elf
  cd /build && cargo build --release -p scrutate --locked -q
  python3 tools/order_file.py --elf "$SCRUTATE_LINUX_ORDER.map" "$SCRUTATE_LINUX_ORDER" > /dev/null
  cargo build --release -p scrutate --locked -q
  python3 tools/order_file.py --elf-check "$SCRUTATE_LINUX_ORDER.map" "$SCRUTATE_LINUX_ORDER" > /dev/null
  sha256sum target/release/scrutate | cut -d" " -f1
  rustc --version
  . /etc/os-release && echo "$PRETTY_NAME"'
for img in rust:1-slim-bookworm golang:1.26-bookworm; do
  tag=${img//[:.]/_}
  docker run --rm --platform linux/arm64 -v "$PWD":/src:ro "$img" bash -c "$build" > "$out/$tag.txt"
  echo "$img: $(tr '\n' ' ' < "$out/$tag.txt")"
done
a=$(head -1 "$out/rust_1-slim-bookworm.txt"); b=$(head -1 "$out/golang_1_26-bookworm.txt")
if [ "$a" = "$b" ]; then echo "REPRODUCIBLE across images: $a"; else echo "NOT REPRODUCIBLE: $a vs $b"; exit 1; fi
