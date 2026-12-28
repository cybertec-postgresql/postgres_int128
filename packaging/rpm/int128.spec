%{!?pgmajorversion:%global pgmajorversion 18}
%global pginstdir /usr/pgsql-%{pgmajorversion}
%global sname int128

Name:		%{sname}_%{pgmajorversion}
Version:	1.0.0
Release:	1%{?dist}
Summary:	128-bit signed integer type for PostgreSQL %{pgmajorversion}
License:	PostgreSQL
URL:		https://github.com/cybertec-postgresql/postgres_int128
Source0:	%{sname}-%{version}.tar.gz

BuildRequires:	gcc, make
BuildRequires:	postgresql%{pgmajorversion}-devel
Requires:	postgresql%{pgmajorversion}-server

%description
The int128 extension adds a signed 128-bit integer type with checked
arithmetic, casts, aggregates, range types and btree, hash, GiST, SP-GiST,
GIN and BRIN operator classes.

%package llvmjit
Summary:	Just-in-time compilation support for %{sname}
Requires:	%{name}%{?_isa} = %{version}-%{release}
Requires:	postgresql%{pgmajorversion}-llvmjit

%description llvmjit
LLVM bitcode that lets the PostgreSQL JIT compiler inline %{sname} functions.

%prep
%setup -q -n %{sname}-%{version}

# The module links to no library in PostgreSQL's libdir, so clear the runpath
# that PGXS would add; rpmbuild on EL 10 rejects it.
%build
%make_build PG_CONFIG=%{pginstdir}/bin/pg_config rpath=

%install
%make_install PG_CONFIG=%{pginstdir}/bin/pg_config rpath=

%files
%license LICENSE
%doc README.md CHANGELOG.md
%{pginstdir}/lib/%{sname}.so
%{pginstdir}/share/extension/%{sname}.control
%{pginstdir}/share/extension/%{sname}--*.sql

%files llvmjit
%{pginstdir}/lib/bitcode/%{sname}*

%changelog
* Mon Dec 28 2026 Hans-Jürgen Schönig <hs@cybertec.at> - 1.0.0-1
- Initial release.
