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

# Cargo config for linkers (use API 21)
mkdir -p .cargo
cat > .cargo/config.toml << CARGO_CFG
[target.aarch64-linux-android]
linker = "$NDK_BIN/aarch64-linux-android21-clang"
ar = "$NDK_BIN/llvm-ar"

[target.armv7-linux-androideabi]
linker = "$NDK_BIN/armv7a-linux-androideabi21-clang"
ar = "$NDK_BIN/llvm-ar"

[target.x86_64-linux-android]
linker = "$NDK_BIN/x86_64-linux-android21-clang"
ar = "$NDK_BIN/llvm-ar"

[target.i686-linux-android]
linker = "$NDK_BIN/i686-linux-android21-clang"
ar = "$NDK_BIN/llvm-ar"
CARGO_CFG

# Export CC/AR for crates that use cc-rs (ring, etc.)
export CC_aarch64_linux_android="$NDK_BIN/aarch64-linux-android21-clang"
export AR_aarch64_linux_android="$NDK_BIN/llvm-ar"
export CXX_aarch64_linux_android="$NDK_BIN/aarch64-linux-android21-clang++"

export CC_armv7_linux_androideabi="$NDK_BIN/armv7a-linux-androideabi21-clang"
export AR_armv7_linux_androideabi="$NDK_BIN/llvm-ar"
export CXX_armv7_linux_androideabi="$NDK_BIN/armv7a-linux-androideabi21-clang++"

export CC_x86_64_linux_android="$NDK_BIN/x86_64-linux-android21-clang"
export AR_x86_64_linux_android="$NDK_BIN/llvm-ar"
export CXX_x86_64_linux_android="$NDK_BIN/x86_64-linux-android21-clang++"

export CC_i686_linux_android="$NDK_BIN/i686-linux-android21-clang"
export AR_i686_linux_android="$NDK_BIN/llvm-ar"
export CXX_i686_linux_android="$NDK_BIN/i686-linux-android21-clang++"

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
