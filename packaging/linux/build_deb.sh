#!/usr/bin/env bash
# Packages build/linux/x64/release/bundle as a .deb and a portable .tar.gz.
# Run `flutter build linux --release` first. Output goes to dist/.
set -euo pipefail
cd "$(dirname "$0")/../.."

version=$(sed -n 's/^version: *\([0-9.]*\).*/\1/p' pubspec.yaml)
bundle=build/linux/x64/release/bundle
root=$(mktemp -d)
trap 'rm -rf "$root"' EXIT
chmod 755 "$root"
mkdir -p dist

install -d "$root/DEBIAN" "$root/opt/bp-pdf" "$root/usr/bin" \
  "$root/usr/share/applications" "$root/usr/share/doc/bp-pdf"
cp -r "$bundle/." "$root/opt/bp-pdf/"
ln -s /opt/bp-pdf/bp_pdf "$root/usr/bin/bp-pdf"
install -m 644 packaging/linux/com.bpstack.bppdf.desktop "$root/usr/share/applications/"
install -m 644 LICENSE "$root/usr/share/doc/bp-pdf/copyright"
for size in 48 72 96 192 512; do
  install -D -m 644 "assets/icon_$size.png" \
    "$root/usr/share/icons/hicolor/${size}x${size}/apps/com.bpstack.bppdf.png"
done

# libc6 matches Ubuntu 22.04, where the release is built.
cat > "$root/DEBIAN/control" <<EOF
Package: bp-pdf
Version: $version
Section: text
Priority: optional
Architecture: amd64
Maintainer: bpstack <bpstack@users.noreply.github.com>
Homepage: https://github.com/bpstack/bp_pdf
Installed-Size: $(du -sk "$root/opt" | cut -f1)
Depends: libc6 (>= 2.35), libstdc++6, libgtk-3-0, libegl1, libgl1, libgles2
Description: Local-first PDF annotation editor
 Add text, highlights, drawings and whiteout to a PDF, then save or print it.
 Everything runs on your device and the original file is never modified.
EOF

dpkg-deb --root-owner-group --build "$root" "dist/bp_pdf-v$version-linux-amd64.deb"
tar -czf "dist/bp_pdf-v$version-linux-x64.tar.gz" -C "$bundle/.." \
  --transform "s,^bundle,bp_pdf-v$version," bundle
