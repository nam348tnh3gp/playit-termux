#!/usr/bin/env bash
# Clone (or update) official playit-agent, then cross-compile for Android/Termux
# and package as Termux-style .deb
set -euo pipefail

REPO_URL="https://github.com/playit-cloud/playit-agent.git"
SRC_DIR="playit-agent"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"

echo "=== Resolving playit-agent version ==="
# Tag to build: $PLAYIT_VERSION if set, otherwise the latest GitHub release.
TAG="${PLAYIT_VERSION:-}"
if [[ -z "$TAG" ]]; then
  AUTH=()
  [[ -n "${GITHUB_TOKEN:-}" ]] && AUTH=(-H "Authorization: Bearer $GITHUB_TOKEN")
  TAG=$(curl -fsSL "${AUTH[@]}" \
    "https://api.github.com/repos/playit-cloud/playit-agent/releases/latest" 2>/dev/null \
    | python3 -c 'import sys,json; print(json.load(sys.stdin)["tag_name"])' 2>/dev/null || true)
fi
if [[ -n "$TAG" ]]; then
  echo "Using release tag: $TAG"
else
  echo "WARNING: could not get latest release tag, building default branch"
fi

echo "=== Cloning / updating playit-agent ==="
if [[ -d "$SRC_DIR/.git" ]]; then
  echo "Existing clone found, updating..."
  git -C "$SRC_DIR" fetch --tags --force origin
  [[ -n "$TAG" ]] && git -C "$SRC_DIR" checkout -f "$TAG"
else
  echo "Cloning $REPO_URL ..."
  if [[ -n "$TAG" ]]; then
    git clone --depth 1 --branch "$TAG" "$REPO_URL" "$SRC_DIR"
  else
    git clone --depth 1 "$REPO_URL" "$SRC_DIR"
  fi
fi

cd "$SRC_DIR"

echo "=== Setting up Android cross-compile ==="
# Android NDK
if [[ -z "${ANDROID_NDK_HOME:-}" ]]; then
  if [[ -d "$HOME/android-ndk-r27c" ]]; then
    ANDROID_NDK_HOME="$HOME/android-ndk-r27c"
  else
    echo "Downloading Android NDK r27c..."
    curl -L -o /tmp/ndk.zip "https://dl.google.com/android/repository/android-ndk-r27c-linux.zip"
    unzip -q /tmp/ndk.zip -d "$HOME"
    ANDROID_NDK_HOME="$HOME/android-ndk-r27c"
    rm -f /tmp/ndk.zip
  fi
fi
export ANDROID_NDK_HOME
echo "NDK: $ANDROID_NDK_HOME"

NDK_BIN="$ANDROID_NDK_HOME/toolchains/llvm/prebuilt/linux-x86_64/bin"
export PATH="$NDK_BIN:$PATH"

# Rust targets
rustup target add aarch64-linux-android armv7-linux-androideabi x86_64-linux-android i686-linux-android

# Linkers via env vars. These override ANY .cargo/config(.toml) in the repo.
# (playit-agent ships its own .cargo/config, which cargo prefers over
# config.toml, so the old generated config.toml was silently ignored and
# cargo fell back to host `cc` -> "unable to find library -llog/-lunwind".)
rm -f .cargo/config.toml
API=21
declare -A TRIPLE_CLANG=(
  [aarch64_linux_android]="aarch64-linux-android${API}-clang"
  [armv7_linux_androideabi]="armv7a-linux-androideabi${API}-clang"
  [x86_64_linux_android]="x86_64-linux-android${API}-clang"
  [i686_linux_android]="i686-linux-android${API}-clang"
)
for T in "${!TRIPLE_CLANG[@]}"; do
  CLANG="$NDK_BIN/${TRIPLE_CLANG[$T]}"
  [[ -x "$CLANG" ]] || { echo "Missing NDK clang: $CLANG"; exit 1; }
  UP="$(echo "$T" | tr '[:lower:]' '[:upper:]')"
  export "CARGO_TARGET_${UP}_LINKER=$CLANG"
  export "CC_${T}=$CLANG"
  export "CXX_${T}=${CLANG}++"
  export "AR_${T}=$NDK_BIN/llvm-ar"
done

declare -A TARGETS=(
  [aarch64]="aarch64-linux-android"
  [arm]="armv7-linux-androideabi"
  [x86_64]="x86_64-linux-android"
  [i686]="i686-linux-android"
)

# .deb version: $PLAYIT_DEB_VERSION override -> release tag (v stripped)
# -> Cargo version of playitd -> 2.1.0
VERSION="${PLAYIT_DEB_VERSION:-${TAG#v}}"
if [[ -z "$VERSION" ]]; then
  VERSION=$(cargo metadata --no-deps --format-version 1 2>/dev/null | python3 -c '
import sys, json
pk = json.load(sys.stdin)["packages"]
for n in ("playitd", "playit-cli"):
    for p in pk:
        if p["name"] == n:
            print(p["version"]); sys.exit(0)
' 2>/dev/null || true)
fi
VERSION="${VERSION:-2.1.0}"
echo "Package version: $VERSION"
OUTDIR="../target/android-termux"
mkdir -p "$OUTDIR"
echo "$VERSION" > ../target/version

for ARCH in "${!TARGETS[@]}"; do
  TARGET="${TARGETS[$ARCH]}"
  echo "========================================"
  echo "Building $ARCH ($TARGET)"
  echo "========================================"
  cargo build --release --target "$TARGET" -p playitd -p playit-cli --bins

  BINDIR="target/$TARGET/release"
  PKGDIR="$OUTDIR/$ARCH"
  mkdir -p "$PKGDIR/data/data/com.termux/files/usr/bin"

  install -Dm755 "$BINDIR/playitd" "$PKGDIR/data/data/com.termux/files/usr/bin/playitd"
  if [[ -f "$BINDIR/playit-cli" ]]; then
    install -Dm755 "$BINDIR/playit-cli" "$PKGDIR/data/data/com.termux/files/usr/bin/playit-cli"
    ln -sf playit-cli "$PKGDIR/data/data/com.termux/files/usr/bin/playit" || true
  fi
done

echo "Build finished. Run ./package-debs.sh to create Termux .deb files."
