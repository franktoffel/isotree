#!/usr/bin/env bash
#
# build_macos_wheel.sh
# --------------------
# Builds a *portable, multi-threaded* macOS wheel for isotree FROM THIS REPO'S
# OWN SOURCE (the checkout this script lives in), for the Python version you run
# it with, and repairs it with `delocate` so every native library it needs (the
# OpenMP runtime `libomp` and the C++ runtime) is bundled INSIDE the wheel. The
# result installs with a plain `pip install some-file.whl` on any Mac of the same
# CPU architecture -- no compiler, no Homebrew and no conda on the user's machine.
#
# IMPORTANT -- what this script can and cannot do:
#   * It builds a wheel ONLY for macOS, ONLY for this machine's CPU architecture
#     (Apple Silicon -> arm64, Intel Mac -> x86_64), and ONLY for the Python
#     version you launch it with.
#   * You CANNOT build a Windows or Linux wheel from a Mac. Those are produced by
#     the GitHub Actions pipeline at .github/workflows/build-wheels.yml, which
#     runs on real Windows and Linux machines in the cloud.
#
# Multi-threading (the whole point of shipping our own binaries):
#   Apple's compiler does not ship OpenMP. isotree finds it automatically ONLY if
#   Homebrew's `libomp` is installed AND `brew` is on your PATH. This script adds
#   the standard Homebrew locations to PATH for you and refuses to produce a
#   silently single-threaded wheel unless you pass ALLOW_NO_OMP=1.
#     Install it once with:  brew install libomp
#
# Portability vs. raw speed:
#   By default we build a PORTABLE wheel (no `-march=native`) so it runs on every
#   Mac of this architecture. If you only want a wheel for THIS exact machine and
#   want it tuned to this CPU, run:  NATIVE=1 bash build_macos_wheel.sh
#
# Usage (from anywhere):
#   bash build_wheels/scripts/build_macos_wheel.sh
#   NATIVE=1 bash build_wheels/scripts/build_macos_wheel.sh       # tune to this CPU
#   ALLOW_NO_OMP=1 bash build_wheels/scripts/build_macos_wheel.sh # allow 1-thread
#
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/../.." && pwd)"     # isotree repo root (has setup.py)
OUT_DIR="${SCRIPT_DIR}/../wheelhouse"
BUILD_VENV="${SCRIPT_DIR}/../.build-venv"

if [[ ! -f "${REPO_ROOT}/setup.py" ]]; then
  echo "ERROR: expected isotree setup.py at ${REPO_ROOT} but none found." >&2
  exit 1
fi

# --- Make Homebrew's libomp discoverable ------------------------------------
# Homebrew lives in /opt/homebrew on Apple Silicon and /usr/local on Intel.
export PATH="/opt/homebrew/bin:/usr/local/bin:${PATH}"

echo "==> macOS wheel builder for isotree (from local source)"
echo "    Source : ${REPO_ROOT}"
echo "    Python : $(python3 --version 2>&1)  ($(uname -m))"
echo "    Output : ${OUT_DIR}"

# --- Ensure the robin_map submodule is present (isotree uses it) ------------
if [[ ! -e "${REPO_ROOT}/src/robinmap/include/tsl/robin_map.h" ]]; then
  echo "==> Initializing git submodule (robin_map)"
  git -C "${REPO_ROOT}" submodule update --init --recursive
fi

# --- Check for the OpenMP runtime -------------------------------------------
OMP_OK=0
if command -v brew >/dev/null 2>&1 && brew --prefix libomp >/dev/null 2>&1; then
  OMP_OK=1
  echo "    OpenMP : libomp found at $(brew --prefix libomp) -> multi-threaded build"
else
  echo "    OpenMP : libomp NOT found."
  if [[ "${ALLOW_NO_OMP:-0}" != "1" ]]; then
    echo "             Install it with:  brew install libomp"
    echo "             (or re-run with ALLOW_NO_OMP=1 to build a single-threaded wheel)"
    exit 1
  fi
  echo "             ALLOW_NO_OMP=1 set -> building a SINGLE-THREADED wheel anyway."
fi

# --- Portability knob --------------------------------------------------------
if [[ "${NATIVE:-0}" == "1" ]]; then
  echo "    Tuning : NATIVE=1 -> tuned to THIS CPU (wheel is NOT portable)"
  unset DONT_SET_MARCH || true
else
  echo "    Tuning : portable (baseline CPU; runs on any $(uname -m) Mac)"
  export DONT_SET_MARCH=1        # isotree's setup.py reads this and skips -march=native
fi

# 1. Fresh, isolated virtual environment so we don't touch your system Python.
echo "==> Creating build virtual environment"
rm -rf "${BUILD_VENV}"
python3 -m venv "${BUILD_VENV}"
# shellcheck disable=SC1091
source "${BUILD_VENV}/bin/activate"

# 2. Build tooling. `pip wheel` reads this repo's pyproject.toml build deps
#    (cython, setuptools, numpy) and compiles it; `delocate` bundles the external
#    .dylib files (libomp, libc++) into the wheel.
echo "==> Installing build tooling (pip, wheel, delocate)"
python -m pip install --quiet --upgrade pip wheel delocate

# 3. Compile a wheel from THIS REPO's source.
#    --no-cache-dir is essential or pip may hand back a previously built wheel
#    instead of recompiling with our OpenMP/portability flags.
rm -rf "${OUT_DIR}/_raw"
mkdir -p "${OUT_DIR}/_raw"
echo "==> Compiling ${REPO_ROOT} from source (this can take a minute)"
python -m pip wheel "${REPO_ROOT}" \
  --no-deps \
  --no-cache-dir \
  -w "${OUT_DIR}/_raw"

# 4. Repair: copy the linked dylibs (OpenMP runtime, C++ runtime) INTO the wheel
#    and rewrite the load paths so the wheel runs on a clean Mac.
echo "==> Repairing wheel with delocate (bundling native libraries)"
for whl in "${OUT_DIR}/_raw"/isotree-*.whl; do
  delocate-wheel -w "${OUT_DIR}" -v "${whl}"
done

deactivate

echo
echo "==> Done. Portable wheel(s) written to:"
ls -1 "${OUT_DIR}"/isotree-*.whl
if [[ "${OMP_OK}" == "1" ]]; then
  echo "    (multi-threaded: bundled libomp)"
fi
