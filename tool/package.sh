#!/bin/sh
# Builds pomelo for this machine into dist/pomelo_<version>_<os>_<arch>.tar.gz.
#
#   tool/package.sh 0.2.0
#
# The archive holds bin/pomelo and the libraries it needs in lib/, which have
# to stay next to each other.
set -eu

version=$1
cd "$(dirname "$0")/.."

os=$(uname -s | tr '[:upper:]' '[:lower:]')
case $(uname -m) in
  arm64 | aarch64) arch=arm64 ;;
  *) arch=amd64 ;;
esac

cat > lib/src/version.dart <<DART
/// Pomelo's version. The release workflow writes the tag here before it
/// builds.
const pomeloVersion = '$version';
DART

dart pub get --enforce-lockfile
dart build cli --output build/cli

mkdir -p dist
archive=dist/pomelo_${version}_${os}_${arch}.tar.gz
tar -czf "$archive" -C build/cli/bundle bin lib -C ../../.. LICENSE README.md
echo "$archive"
