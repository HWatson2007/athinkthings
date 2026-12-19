#!/usr/bin/env bash
# Builds a release and packs it as a Debian package under build/deb/.
set -euo pipefail
# Package contents must not inherit a group-writable umask.
umask 022
cd "$(dirname "$0")/.."

id=app.athinkthings.athinkthings
version=$(sed -n 's/^version: *\([^ +]*\).*/\1/p' pubspec.yaml)
arch=$(dpkg --print-architecture)
case $arch in
  amd64) flutter_arch=x64 ;;
  arm64) flutter_arch=arm64 ;;
  *) echo "Unsupported architecture: $arch" >&2; exit 1 ;;
esac

flutter build linux --release
bundle=build/linux/$flutter_arch/release/bundle

stage=$(mktemp -d)
trap 'rm -rf -- "${stage:?}"' EXIT

app=$stage/usr/lib/athinkthings
mkdir -p "$app" "$stage/usr/bin" "$stage/usr/share/applications" \
  "$stage/usr/share/icons/hicolor/scalable/apps" "$stage/DEBIAN" "$stage/debian"
cp -r "$bundle/." "$app/"
# The program finds its data/ and lib/ next to the real file, so a link works.
ln -s ../lib/athinkthings/athinkthings "$stage/usr/bin/athinkthings"
cp "packaging/$id.desktop" "$stage/usr/share/applications/"
cp "packaging/$id.svg" "$stage/usr/share/icons/hicolor/scalable/apps/"

# Library dependencies, read from the binaries themselves.
printf 'Source: athinkthings\n\nPackage: athinkthings\nArchitecture: any\n' \
  > "$stage/debian/control"
libraries=$(cd "$stage" && dpkg-shlibdeps -O --ignore-missing-info \
  -l"$app/lib" "$app/athinkthings" "$app"/lib/*.so 2>/dev/null |
  sed -n 's/^shlibs:Depends=//p')
rm -r -- "${stage:?}/debian"
[ -n "$libraries" ] || { echo "Could not determine dependencies" >&2; exit 1; }

chmod -R u=rwX,go=rX "$stage"

cat > "$stage/DEBIAN/control" <<CONTROL
Package: athinkthings
Version: $version
Section: utils
Priority: optional
Architecture: $arch
Maintainer: aThinkThings <noreply@athinkthings.invalid>
Installed-Size: $(du -sk "$stage/usr" | cut -f1)
Depends: $libraries, tzdata
Recommends: fonts-ubuntu, fonts-noto-cjk
Description: Schedule manager with a day view and a folder hierarchy
 aThinkThings shows the schedule of a day and keeps tasks in folders.
 Changes to tasks and folders are recorded, and notes keep every revision.
 Data stays on this machine unless sync to a server of your own is turned on.
CONTROL

mkdir -p build/deb
package=build/deb/athinkthings_${version}_${arch}.deb
dpkg-deb --root-owner-group --build "$stage" "$package" > /dev/null
echo "Built $package"
