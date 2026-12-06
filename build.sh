#!/usr/bin/env bash
# Clone (or update) official playit-agent, then cross-compile for Android/Termux
# and package as Termux-style .deb
set -euo pipefail

REPO_URL="https://github.com/playit-cloud/playit-agent.git"
SRC_DIR="playit-agent"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"

echo "=== Cloning / updating playit-agent ==="
if [[ -d "$SRC_DIR/.git" ]]; then
  echo "Existing clone found, pulling latest..."
  git -C "$SRC_DIR" pull --ff-only
else
  echo "Cloning $REPO_URL ..."
  git clone --depth 1 "$REPO_URL" "$SRC_DIR"
fi

cd "$SRC_DIR"

# Optional: checkout specific tag/branch if set
if [[ -n "${PLAYIT_VERSION:-}" ]]; then
  git checkout "$PLAYIT_VERSION"
fi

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

VERSION=$(grep -m1 '^version' Cargo.toml | sed 's/.*"\(.*\)".*/\1/' || echo "2.1.0")
OUTDIR="../target/android-termux"
mkdir -p "$OUTDIR"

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
