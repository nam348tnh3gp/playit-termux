#!/usr/bin/env bash
# Package built binaries into Termux-style .deb
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"

VERSION="${PLAYIT_DEB_VERSION:-$(cat target/version 2>/dev/null || echo 2.1.0)}"
echo "Package version: $VERSION"
OUTDIR="target/android-termux"
DEBDIR="target/debs"
mkdir -p "$DEBDIR"

for ARCH in aarch64 arm x86_64 i686; do
  PKGDIR="$OUTDIR/$ARCH"
  [[ -d "$PKGDIR/data" ]] || { echo "Skip $ARCH"; continue; }

  DEBNAME="playit_${VERSION}_${ARCH}.deb"
  echo "Packaging $DEBNAME"

  CONTROLDIR="$PKGDIR/DEBIAN"
  mkdir -p "$CONTROLDIR"
  cat > "$CONTROLDIR/control" << CONTROL
Package: playit
Version: $VERSION
Architecture: $ARCH
Maintainer: playit-termux <builder@local>
Description: playit.gg agent for Termux (daemon + CLI)
 Minimum 2 binaries: playitd (daemon) and playit-cli.
Homepage: https://playit.gg
CONTROL

  SIZE=$(du -sk "$PKGDIR/data" | cut -f1)
  echo "Installed-Size: $SIZE" >> "$CONTROLDIR/control"

  dpkg-deb --build --root-owner-group "$PKGDIR" "$DEBDIR/$DEBNAME"
  echo "Created $DEBDIR/$DEBNAME"
done

echo "Done. Install in Termux with: pkg install ./playit_*.deb"
