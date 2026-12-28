#!/bin/sh
# Runs inside a Debian or Ubuntu container; started by build.sh.
set -eux
export DEBIAN_FRONTEND=noninteractive

apt-get update
apt-get install -y --no-install-recommends ca-certificates gnupg postgresql-common
/usr/share/postgresql-common/pgdg/apt.postgresql.org.sh -y

pkgs="build-essential debhelper postgresql-server-dev-all"
for v in $PG_VERSIONS; do
	pkgs="$pkgs postgresql-$v postgresql-server-dev-$v"
done
apt-get install -y --no-install-recommends $pkgs

cd "/build/int128-$VERSION"
# Restrict the package list to the requested major versions.
export PG_SUPPORTED_VERSIONS="$PG_VERSIONS"
pg_buildext updatecontrol
dpkg-buildpackage -us -uc -b

apt-get install -y /build/postgresql-*-int128_*.deb
# Test the installed packages, not the build tree.
make clean PG_CONFIG="/usr/lib/postgresql/${PG_VERSIONS%% *}/bin/pg_config"
for v in $PG_VERSIONS; do
	pg_virtualenv -v "$v" make installcheck \
		PG_CONFIG="/usr/lib/postgresql/$v/bin/pg_config" ||
		{ cat regression.diffs; exit 1; }
done

cp /build/*.deb /output/
