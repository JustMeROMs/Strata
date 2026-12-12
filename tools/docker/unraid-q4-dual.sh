#!/bin/sh
# Build and start Strata with Qwen4-35B-A3B split over two NVIDIA cards, in Docker, from this source tree.
# Written for an Unraid server; any Linux x86-64 host with Docker, the NVIDIA Container Toolkit and driver 580+ works the same way.
# Guide: docs/DUAL_GPU_UNRAID.md
# MIT License, the same as Strata (LICENSE in the repository root).
#
#   sh tools/docker/unraid-q4-dual.sh
#
# It does what the guide's steps do, in order:
#   1. builds the image strata:q4-dual from source (docker build -f tools/docker/Dockerfile.src)
#   2. builds the Qwen4 engine package (strata-q4-lite, SHAPE=q4_lite) for the same cards
#   3. makes an API key (or uses API_KEY), creates the container, copies the Qwen4 engine in and starts it
# Nothing is pushed anywhere. The model (about 12 GB for Compact) downloads on the first start.
#
# Settings (environment variables, all optional):
#   ARCHS      CUDA architectures to build for. Default "75;86": GTX 16 / RTX 20 (75) and RTX 30 (86).
#   MODEL      Compact (default), Balanced or Ultra
#   GPUS       card numbers as nvidia-smi lists them. Default 0,1
#   PORT       port on the server. Default 8085
#   NAME       container name. Default strata-q4
#   DATA       folder for the model, settings and key. Default /mnt/user/appdata/strata-q4
#   API_KEY    use this key instead of making one
#   REPLACE=1  remove an existing container called $NAME first (the model files in $DATA are kept)
#   SKIP_BUILD=1  skip steps 1 and 2 (the image and out-q4lite/ already exist)
set -eu

ARCHS=${ARCHS:-75;86}
MODEL=${MODEL:-Compact}
GPUS=${GPUS:-0,1}
PORT=${PORT:-8085}
NAME=${NAME:-strata-q4}
DATA=${DATA:-/mnt/user/appdata/strata-q4}
IMAGE=strata:q4-dual
CUDA_IMAGE=nvidia/cuda:13.0.0-devel-ubuntu24.04

say() { printf '\n==> %s\n' "$*"; }
die() { printf '\nSTOPPED: %s\n' "$*" >&2; exit 1; }

repo=$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd -P)
cd "$repo"
[ -f tools/docker/Dockerfile.src ] || die "run this from a Strata source folder (tools/docker/Dockerfile.src is missing)"

command -v docker >/dev/null 2>&1 || die "docker is not installed"
command -v nvidia-smi >/dev/null 2>&1 || die "nvidia-smi was not found: install the NVIDIA driver (Unraid: the Nvidia Driver plugin)"
driver=$(nvidia-smi --query-gpu=driver_version --format=csv,noheader | head -1)
major=${driver%%.*}
[ "${major:-0}" -ge 580 ] 2>/dev/null || die "NVIDIA driver $driver is older than 580; this build uses CUDA 13"
say "NVIDIA driver $driver; cards:"
nvidia-smi --query-gpu=index,name,memory.total --format=csv,noheader

# the commit this tree is from: git, else the GitHub archive folder name Strata-<40 hex>
commit=${STRATA_COMMIT:-}
[ -n "$commit" ] || commit=$(git -C "$repo" rev-parse HEAD 2>/dev/null || true)
[ -n "$commit" ] || commit=$(basename "$repo" | sed -n 's/^[Ss]trata-\([0-9a-f]\{40\}\)$/\1/p')
if [ -z "$commit" ]; then
  # a branch archive (Strata-main) has no commit in its name; the build only records it, so a placeholder is used
  commit=0000000000000000000000000000000000000000
  echo "note: this folder has no git history, so the build records commit $commit (set STRATA_COMMIT=<hash> to record the real one)"
fi

if docker container inspect "$NAME" >/dev/null 2>&1; then
  [ "${REPLACE:-0}" = 1 ] || die "a container called $NAME already exists. Stop it and run again with REPLACE=1 (the model files in $DATA are kept), or set NAME=another-name"
  say "Removing the old container $NAME (model files in $DATA are kept)"
  docker rm -f "$NAME" >/dev/null
fi

if [ "${SKIP_BUILD:-0}" != 1 ]; then
  say "Step 1 of 3: building the image $IMAGE for CUDA architectures $ARCHS (20-60 minutes the first time)"
  docker build -t "$IMAGE" --build-arg STRATA_COMMIT="$commit" --build-arg CUDA_ARCHITECTURES="$ARCHS" \
    --build-arg BUILD_HY4=0 --build-arg BUILD_INKLING=0 --build-arg BUILD_VISION=0 \
    -f tools/docker/Dockerfile.src .

  say "Step 2 of 3: building the Qwen4 engine package for $ARCHS (30-60 minutes)"
  rm -rf out-q4lite
  docker run --rm -v "$repo":/src -w /src -e ARCHS="$ARCHS" -e Q4LITE_ARCHS="$ARCHS" "$CUDA_IMAGE" bash -c '
    set -e
    apt-get update
    apt-get install -y --no-install-recommends build-essential git python3 python3-venv python3-pip libgomp1 libatomic1 unzip
    python3 -m venv /venv
    /venv/bin/pip install --no-cache-dir -r terminal/requirements.txt -r terminal/requirements-build.txt
    export PATH=/venv/bin:$PATH
    SHAPE=q4_lite VARIANT=cuda13 BUILD_VISION=0 STRATA_KEEP_SYMBOLS=0 OUT=/src/out-q4lite PYTHON=/venv/bin/python sh tools/packaging/build_cuda_linux.sh'
fi
ls out-q4lite/*/engine-component.json >/dev/null 2>&1 || die "out-q4lite/ has no engine package (step 2 did not finish)"

say "Step 3 of 3: the API key and the container"
mkdir -p "$DATA"
keyfile="$DATA/api-key.txt"
if [ -n "${API_KEY:-}" ]; then
  key=$API_KEY
elif [ -s "$keyfile" ]; then
  key=$(cat "$keyfile")
else
  key=$(openssl rand -hex 24 2>/dev/null || head -c 24 /dev/urandom | od -An -tx1 | tr -d ' \n')
fi
umask 077; printf '%s\n' "$key" > "$keyfile"

docker create --name "$NAME" --runtime=nvidia --gpus all -p "$PORT:8080" \
  --ulimit memlock=-1:-1 --shm-size 2g --stop-timeout 120 -v "$DATA:/data" \
  -e FAMILY=qwen4-35b-a3b -e MODEL="$MODEL" -e GPUS="$GPUS" -e STRATA_QWEN4_ON_MAIN=1 \
  -e STRATA_BIND=0.0.0.0 -e API_KEY="$key" "$IMAGE" >/dev/null
# the Qwen4 engine of this tree: newer than the released one the container would fetch, so Strata uses it
docker cp out-q4lite/. "$NAME":/opt/strata/components/shapes/q4_lite/engine/ >/dev/null
docker start "$NAME" >/dev/null

ip=$(hostname -I 2>/dev/null | awk '{print $1}')
say "Started. The first start downloads the model (about 12 GB for Compact) and prepares it once."
cat <<EOF

  Web page   http://${ip:-<server-ip>}:$PORT        (key: About > Settings > API key)
  API        http://${ip:-<server-ip>}:$PORT/v1
  API key    saved in $keyfile
             show it: cat $keyfile

  Watch it start:   docker logs -f $NAME      (Ctrl+C stops watching, Strata keeps running)
  Both cards in use: nvidia-smi --query-gpu=index,memory.used --format=csv
  Stop:             docker stop $NAME
EOF
