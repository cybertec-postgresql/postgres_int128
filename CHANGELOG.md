# Changelog

## 1.0.0 — 2026-12-28

Initial release.

- Signed 128-bit integers with checked arithmetic, bitwise operations,
  text and binary I/O, and casts to and from PostgreSQL numeric types.
- Btree, hash, GiST, SP-GiST, GIN and BRIN operator classes, including
  btree skip scan support on PostgreSQL 18 and later.
- Discrete `int128range` and `int128multirange` types.
- Parallel aggregates with numeric accumulation for sums, averages,
  variance and standard deviation.
- Mathematical functions, series generation and exact integer distances.
- Debian and RPM packaging for the PostgreSQL apt and yum repositories.
