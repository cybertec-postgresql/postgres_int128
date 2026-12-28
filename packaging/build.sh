#!/bin/sh
# Build and test packages for one distribution in a clean container.
#
# Usage: packaging/build.sh IMAGE [PG_MAJOR...]
#   IMAGE     e.g. debian:trixie, ubuntu:noble, almalinux:9, fedora:44
#   PG_MAJOR  default: 17 18 19 (17 18 on EL 8)
#
# PLATFORM (e.g. linux/amd64) selects the architecture. Results are written to
# dist/<image>-<arch>/.
set -eu

if [ $# -lt 1 ]; then
	sed -n '2,10s/^# \{0,1\}//p' "$0" >&2
	exit 2
fi
image=$1
shift
case $image in
	debian:* | ubuntu:*) family=deb ;;
	almalinux:8 | rockylinux/rockylinux:8) family=rpm; [ $# -gt 0 ] || set -- 17 18 ;;
	almalinux:* | rockylinux/rockylinux:* | fedora:*) family=rpm ;;
	*) echo "unsupported image: $image" >&2; exit 2 ;;
esac
[ $# -gt 0 ] || set -- 17 18 19

root=$(cd "$(dirname "$0")/.." && pwd)
platform=${PLATFORM:-linux/$(docker version --format '{{.Server.Arch}}')}
out=$root/dist/$(echo "$image" | tr ':/' '--')-${platform#linux/}
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

# Package the working tree: tracked files and new files that are not ignored.
version=$(sed -n "s/^default_version = '\(.*\)'/\1/p" "$root/int128.control")
(cd "$root" && git ls-files -z --cached --others --exclude-standard |
	COPYFILE_DISABLE=1 tar --no-xattrs --null -T - -czf "$work/source.tar.gz")
mkdir "$work/int128-$version"
tar -xzf "$work/source.tar.gz" -C "$work/int128-$version"
COPYFILE_DISABLE=1 tar --no-xattrs -C "$work" -czf "$work/int128-$version.tar.gz" "int128-$version"

rm -rf "$out"
mkdir -p "$out"
docker run --rm --platform "$platform" \
	-v "$work:/input:ro" -v "$out:/output" \
	-e VERSION="$version" -e PG_VERSIONS="$*" \
	"$image" sh -c "mkdir /build && tar -xzf /input/int128-$version.tar.gz -C /build &&
		sh /build/int128-$version/packaging/build-$family.sh"
echo "packages written to $out"
