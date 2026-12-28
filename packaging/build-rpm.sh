#!/bin/sh
# Runs inside an EL or Fedora container; started by build.sh.
set -eux
. /etc/os-release
arch=$(uname -m)
repos=https://download.postgresql.org/pub/repos/yum/reporpms

if [ "$ID" = fedora ]; then
	dnf install -y "$repos/F-$VERSION_ID-$arch/pgdg-fedora-repo-latest.noarch.rpm"
else
	el=${VERSION_ID%%.*}
	dnf install -y "$repos/EL-$el-$arch/pgdg-redhat-repo-latest.noarch.rpm" \
		epel-release dnf-plugins-core
	# postgresqlNN-devel needs packages from CodeReady Builder / PowerTools.
	if [ "$el" = 8 ]; then
		dnf config-manager --set-enabled powertools
	else
		dnf config-manager --set-enabled crb
	fi
	# Hide the distribution's own PostgreSQL module.
	if [ "$el" -lt 10 ]; then
		dnf module disable -y postgresql
	fi
fi

pkgs="rpm-build gcc make diffutils"
for v in $PG_VERSIONS; do
	pkgs="$pkgs postgresql$v-server postgresql$v-devel"
done
dnf install -y $pkgs

# /etc/os-release also sets VERSION; take ours from the source directory.
src=$(echo /build/int128-*)
version=${src##*-}
mkdir -p /root/rpmbuild/SOURCES
cp "/input/int128-$version.tar.gz" /root/rpmbuild/SOURCES/
for v in $PG_VERSIONS; do
	rpmbuild -bb --define "pgmajorversion $v" "$src/packaging/rpm/int128.spec"
done
dnf install -y /root/rpmbuild/RPMS/*/int128_*.rpm

# Test the installed packages, not the build tree.
chown -R postgres "$src"
for v in $PG_VERSIONS; do
	bin=/usr/pgsql-$v/bin
	su postgres -c "set -e
		$bin/initdb -D /tmp/pg$v -A trust --no-locale -E UTF8
		$bin/pg_ctl -D /tmp/pg$v -l /tmp/pg$v.log -o '-k /tmp' -w start
		cd $src
		PGHOST=/tmp make installcheck PG_CONFIG=$bin/pg_config ||
			{ cat regression.diffs; exit 1; }
		$bin/pg_ctl -D /tmp/pg$v -w stop"
done

cp /root/rpmbuild/RPMS/*/*.rpm /output/
