# int128 1.0.0 — a 128-bit integer type for PostgreSQL

`int128` adds a native 128-bit signed integer type to PostgreSQL 17, 18 and 19.
It stores values from `-170141183460469231731687303715884105728` to
`170141183460469231731687303715884105727`. It is implemented in C on top of
the compiler's `__int128` type, with checked arithmetic, full text and binary
I/O, casts to and from the standard numeric types, and operator classes for
the btree, hash, GiST, SP-GiST, GIN and BRIN access methods.

The type is intended for identifiers, counters, monetary amounts in minor
units, hashes, and any other value that outgrows `bigint` but does not need
the arbitrary precision (and per-value overhead) of `numeric`.

```sql
CREATE EXTENSION int128;

CREATE TABLE ledger (
    id      int128 PRIMARY KEY,
    amount  int128 NOT NULL
);

INSERT INTO ledger VALUES
    (1, 170141183460469231731687303715884105727),
    (2, -170141183460469231731687303715884105728);

SELECT sum(amount) FROM ledger;
```

## Contents

- [Features](#features)
- [Requirements](#requirements)
- [Installation](#installation)
- [Packages](#packages)
- [The type](#the-type)
- [Value range](#value-range)
- [Operators](#operators)
- [Functions](#functions)
- [Mathematical functions](#mathematical-functions)
- [Casts](#casts)
- [Index support](#index-support)
- [Aggregates](#aggregates)
- [Window functions](#window-functions)
- [Range types](#range-types)
- [Performance notes](#performance-notes)
- [Limitations](#limitations)
- [Backing up custom type comments](#backing-up-custom-type-comments)
- [Regression tests](#regression-tests)
- [License](#license)

## Features

- Signed 128-bit integer with the range
  `-170141183460469231731687303715884105728` to
  `170141183460469231731687303715884105727`.
- Overflow-checked arithmetic: `+`, `-`, `*`, `/`, `%`, unary `-`, `abs()`,
  `gcd()` and `lcm()` raise `int128 out of range` instead of wrapping.
- Bitwise operators `&`, `|`, `#` (XOR), `~`, `<<` and `>>`.
- Text and binary I/O, so `COPY ... WITH (FORMAT binary)` and client
  binary protocols work.
- Implicit casts from `smallint`, `integer` and `bigint` and to `numeric`.
  Conversions to floating point and conversions that can overflow or round
  on input use assignment casts.
- btree, hash, GiST, SP-GiST, GIN and BRIN operator classes, including BRIN
  `minmax` and `minmax-multi`.
- btree skip-scan support on PostgreSQL 18 and later.
- GiST support for exclusion constraints and index-only scans.
- SP-GiST support using a binary search tree over the 128-bit value.
- GIN support for equality, `= ANY(array)` and multicolumn GIN indexes.
- `sum()`, `avg()`, `min()` and `max()` aggregates, all parallel safe.
- Mathematical functions: rounding, powers, roots, logarithms,
  trigonometry, `bit_count()`, `width_bucket()`, `random()` and `to_char()`.
- Statistical aggregates: `stddev()`, `stddev_samp()`, `stddev_pop()`,
  `variance()`, `var_samp()` and `var_pop()`.
- Bitwise aggregates: `bit_and()`, `bit_or()` and `bit_xor()`.
- `generate_series()`, `scale()`, `min_scale()`, `trim_scale()`,
  `int128_inc()`, `int128_dec()` and `pg_size_pretty()`.
- `int128range` and `int128multirange` range types, including GiST-indexed
  range columns.
- Exact integer distance ordering through the `<->` operator.
- Sort support, btree deduplication and `in_range` support for window
  functions.
- Works as a primary key, unique key, foreign key, hash/range partition key,
  hash join key and merge join key.

## Requirements

- PostgreSQL 17, 18 or 19.
- A 64-bit platform with a compiler that provides native 128-bit integers
  (`__int128`). GCC and Clang on x86-64 and AArch64 qualify. The build fails
  with a clear error if the compiler does not support the type.
- PostgreSQL server development headers (`postgresql-server-dev-*` or a
  source/`pg_config` installation).

## Installation

Build and install with PGXS:

```sh
make PG_CONFIG=/path/to/pg_config
make install PG_CONFIG=/path/to/pg_config
```

Then, in each database that needs the type:

```sql
CREATE EXTENSION int128;
```

The extension is relocatable, so it can be installed into any schema:

```sql
CREATE SCHEMA types;
CREATE EXTENSION int128 SCHEMA types;
```

### SQL compatibility

The extension uses PostgreSQL's built-in numeric functions for two-argument
`round()`, `trunc()`, `log()` and `div()`, as well as `scale()`, `min_scale()`
and `trim_scale()`. It also uses the built-in numeric versions of `power()`,
`pow()`, `^` and four-argument `width_bucket()`. In prepared statements,
untyped parameters paired with an `int128` in these operations accept
fractions without rounding them to integers. The implicit cast from `int128` to `numeric` is exact.
Ordinary calls with integer literals, quoted numbers or untyped parameters
continue to use PostgreSQL's functions.

Use `int128_round()`, `int128_trunc()` or the `/` operator when the result
must fit in an `int128`. Use `int128_factorial()` for an `int128` argument.
For example, the following query returns the same rounded value in two
different result types.

```sql
SELECT round(12345::int128, -2) AS numeric_result,
       int128_round(12345::int128, -2) AS int128_result;
```

## Packages

The repository builds `.deb` and `.rpm` packages against the PostgreSQL
community repositories ([apt](https://apt.postgresql.org/) and
[yum](https://yum.postgresql.org/)):

| Distribution | Container image | PostgreSQL | Package name |
| --- | --- | --- | --- |
| Debian 12, 13 | `debian:bookworm`, `debian:trixie` | 17, 18, 19 | `postgresql-NN-int128` |
| Ubuntu 22.04, 24.04, 26.04 | `ubuntu:jammy`, `ubuntu:noble`, `ubuntu:resolute` | 17, 18, 19 | `postgresql-NN-int128` |
| RHEL, AlmaLinux, Rocky Linux 8 | `almalinux:8` | 17, 18 | `int128_NN` |
| RHEL, AlmaLinux, Rocky Linux 9, 10 | `almalinux:9`, `almalinux:10` | 17, 18, 19 | `int128_NN` |
| Fedora 44, 45 (x86-64 only) | `fedora:44`, `fedora:45` | 17, 18, 19 | `int128_NN` |

With Docker installed, build and test the packages for one distribution:

```sh
packaging/build.sh debian:trixie
packaging/build.sh almalinux:9
PLATFORM=linux/amd64 packaging/build.sh fedora:44
```

The script builds in a clean container, installs the packages, runs the
regression suite against them and writes the results to `dist/`. To build for
a subset of major versions, list them after the image:
`packaging/build.sh debian:trixie 18`. `PLATFORM` selects the architecture.

Install a package with the system package manager, which pulls in the server
from the PostgreSQL repository:

```sh
sudo apt install ./postgresql-18-int128_1.0.0-1_amd64.deb
sudo dnf install ./int128_18-1.0.0-1.el9.x86_64.rpm
```

The `packages` GitHub workflow runs the same script for every distribution and
keeps the packages as build artifacts. Nothing is published to a package
repository.

## The type

| Property | Value |
| --- | --- |
| SQL name | `int128` |
| Range | `-170141183460469231731687303715884105728` to `170141183460469231731687303715884105727` |
| Internal length | 16 bytes, fixed |
| Passed by value | no |
| Alignment | `double` (8 bytes) |
| Storage | `plain` (never toasted) |
| Category | `N` (numeric) |
| Typmod | none |

## Value range

| | Value |
| --- | --- |
| **Minimum** | `-170141183460469231731687303715884105728` |
| **Maximum** | `170141183460469231731687303715884105727` |
| Bits | 128, signed two's complement |
| Decimal digits | 39 (maximum) |

The minimum is `-2^127`; the maximum is `2^127 - 1`. Values outside this
range are rejected on input, and arithmetic that would leave the range raises
`int128 out of range`:

```sql
SELECT '170141183460469231731687303715884105727'::int128;   -- maximum
SELECT '-170141183460469231731687303715884105728'::int128;  -- minimum
SELECT '170141183460469231731687303715884105728'::int128;   -- error
```

Output is decimal. Input accepts an optional sign, surrounding whitespace,
digit separators and the same hexadecimal, octal and binary prefixes as
`bigint`. A single underscore can separate digits or follow a base prefix.

```sql
SELECT '42'::int128, '  -42  '::int128, '+7'::int128;
SELECT '1_000'::int128, '0xFF'::int128, '0o77'::int128, '-0b_101'::int128;
```

Out-of-range input is rejected:

```text
SELECT '170141183460469231731687303715884105728'::int128;
ERROR:  value "170141183460469231731687303715884105728" is out of range for type int128
```

PostgreSQL stores the 16 bytes inline in a tuple. During execution a
`Datum` holds a pointer to those bytes because the value exceeds one
machine word.

## Operators

| Operator | Left | Right | Result | Description |
| --- | --- | --- | --- | --- |
| `=` | `int128` | `int128` | `boolean` | equal |
| `<>` | `int128` | `int128` | `boolean` | not equal |
| `<` | `int128` | `int128` | `boolean` | less than |
| `<=` | `int128` | `int128` | `boolean` | less than or equal |
| `>` | `int128` | `int128` | `boolean` | greater than |
| `>=` | `int128` | `int128` | `boolean` | greater than or equal |
| `+` | `int128` | `int128` | `int128` | addition |
| `+` | — | `int128` | `int128` | identity |
| `^` | `int128` | `int128` | `numeric` | exponentiation using `power()` |
| `-` | `int128` | `int128` | `int128` | subtraction |
| `*` | `int128` | `int128` | `int128` | multiplication |
| `/` | `int128` | `int128` | `int128` | division, truncating toward zero |
| `%` | `int128` | `int128` | `int128` | remainder |
| `-` | — | `int128` | `int128` | negation |
| `@` | — | `int128` | `int128` | absolute value |
| `&` | `int128` | `int128` | `int128` | bitwise AND |
| `\|` | `int128` | `int128` | `int128` | bitwise OR |
| `#` | `int128` | `int128` | `int128` | bitwise XOR |
| `~` | — | `int128` | `int128` | bitwise NOT |
| `<<` | `int128` | `integer` | `int128` | left shift |
| `>>` | `int128` | `integer` | `int128` | arithmetic right shift |
| `<->` | `int128` | `int128` | `int128` | distance, `abs(a - b)` |

All six comparisons accept `real` or `double precision` in either position.
They compare the exact integer with the stored floating-point value. For
example, `9007199254740993::int128 > 9007199254740992::float8` is true.
NaN sorts above every integer. Mixed floating-point comparisons do not
provide an `int128` index search condition. The extension uses the domain
`int128_float_operand` internally to keep integer comparisons indexable.

The equality operator carries `HASHES` and `MERGES`, so hash joins and merge
joins are available. Selectivity is estimated with the standard scalar
selectivity functions.

Shift semantics are fully defined, unlike the platform-dependent behaviour of
out-of-range shifts on `bigint`:

- A negative shift count reverses the direction (`x << -3` is `x >> 3`).
- A left shift of 128 or more bits yields `0`.
- A right shift of 128 or more bits yields `0` for non-negative values and
  `-1` for negative values.

## Functions

| Function | Result | Description |
| --- | --- | --- |
| `abs(int128)` | `int128` | absolute value |
| `int128_div(int128, int128)` | `int128` | checked division, equivalent to `/` |
| `div(int128, int128)` | `numeric` | built-in truncating division |
| `mod(int128, int128)` | `int128` | remainder |
| `gcd(int128, int128)` | `int128` | greatest common divisor |
| `lcm(int128, int128)` | `int128` | least common multiple |
| `int128_cmp(int128, int128)` | `integer` | btree comparator (-1, 0, 1) |
| `int128_hash(int128)` | `integer` | hash support function |
| `int128_hash_extended(int128, bigint)` | `bigint` | seeded hash support function |
| `int128_send(int128)` | `bytea` | binary output |
| `int128_recv(internal)` | `int128` | binary input |
| `int128_in(cstring)` | `int128` | text input |
| `int128_out(int128)` | `cstring` | text output |
| `int128_sortsupport(internal)` | `void` | btree sort support |
| `int128_in_range(int128, int128, int128, boolean, boolean)` | `boolean` | window frame support |
| `int128range_subdiff(int128, int128)` | `double precision` | `subtype_diff` for range types |
| `generate_series(int128, int128)` | `setof int128` | inclusive series |
| `generate_series(int128, int128, int128)` | `setof int128` | inclusive series with step |
| `scale(int128)` | `integer` | always 0 |
| `min_scale(int128)` | `integer` | always 0 |
| `trim_scale(int128)` | `numeric` | built-in, returns the same value |
| `int128_inc(int128)` | `int128` | add one |
| `int128_dec(int128)` | `int128` | subtract one |
| `pg_size_pretty(int128)` | `text` | human-readable size |
| `width_bucket(int128, int128[])` | `integer` | built-in array-threshold form |
| `int128_dist(int128, int128)` | `int128` | absolute difference, used by `<->` |

`gcd()` and `lcm()` follow the same conventions as their `bigint`
counterparts: `gcd(x, 0) = abs(x)`, `gcd(0, 0) = 0`, and `lcm(x, 0) = 0`.
Results that cannot be represented raise `int128 out of range`.

## Mathematical functions

Most mathematical functions are `IMMUTABLE PARALLEL SAFE`. Locale-sensitive
`to_char()` is `STABLE PARALLEL SAFE`. The `random()` function is
`VOLATILE PARALLEL RESTRICTED` and shares PostgreSQL's `setseed()` stream.

`sin()`, `cos()`, `tan()` and `cot()` take angles in radians. For integer
magnitudes above 2^53, they reduce the angle to a small remainder using
high-precision decimal arithmetic before converting to `double precision`.
This preserves the difference between adjacent large angles. The final
results are floating-point approximations.

`atan2(y, x)` accepts an `int128` paired with another integer, `numeric`,
`real` or `double precision` in either position. It converts both coordinates
to `double precision` for the calculation.

| Function | Returns | Notes |
| --- | --- | --- |
| `round(int128)` | `int128` | identity |
| `int128_round(int128, int)` | `int128` | rounds to `10^-n` for negative `n`; half away from zero |
| `trunc(int128)` | `int128` | identity |
| `int128_trunc(int128, int)` | `int128` | truncates to `10^-n` for negative `n` |
| `ceil(int128)` | `int128` | identity |
| `ceiling(int128)` | `int128` | identity |
| `floor(int128)` | `int128` | identity |
| `sign(int128)` | `int128` | -1, 0 or 1 |
| `power(int128, int128)` | `numeric` | |
| `pow(int128, int128)` | `numeric` | alias for `power` |
| `sqrt(int128)` | `numeric` | |
| `cbrt(int128)` | `float8` | |
| `exp(int128)` | `numeric` | |
| `ln(int128)` | `numeric` | |
| `log(int128)` | `numeric` | base 10 |
| `log10(int128)` | `numeric` | base 10 |
| `log(int128, int128)` | `numeric` | `log(base, value)` |
| `int128_factorial(int128)` | `numeric` | errors for negative input |
| `sin(int128)` | `float8` | |
| `cos(int128)` | `float8` | |
| `tan(int128)` | `float8` | |
| `cot(int128)` | `float8` | |
| `asin(int128)` | `float8` | |
| `acos(int128)` | `float8` | |
| `atan(int128)` | `float8` | |
| `atan2(int128, int128)` | `float8` | `atan2(y, x)` |
| `sinh(int128)` | `float8` | |
| `cosh(int128)` | `float8` | |
| `tanh(int128)` | `float8` | |
| `asinh(int128)` | `float8` | |
| `acosh(int128)` | `float8` | |
| `atanh(int128)` | `float8` | |
| `degrees(int128)` | `float8` | |
| `radians(int128)` | `float8` | |
| `bit_count(int128)` | `bigint` | number of set bits in the 128-bit representation |
| `width_bucket(int128, int128, int128, int)` | `int4` | |
| `random(int128, int128)` | `int128` | uniform in `[min, max]` |
| `to_char(int128, text)` | `text` | delegates to `to_char(numeric, text)` |

```sql
SELECT int128_round(12345::int128, -2) AS round, sqrt(144::int128), cos(0::int128);
```

```text
 round |        sqrt        | cos
-------+--------------------+-----
 12300 | 12.000000000000000 |   1
```

## Casts

| From | To | Context | Notes |
| --- | --- | --- | --- |
| `smallint` | `int128` | implicit | lossless |
| `integer` | `int128` | implicit | lossless |
| `bigint` | `int128` | implicit | lossless |
| `numeric` | `int128` | assignment | rounds half away from zero; range checked |
| `real` | `int128` | assignment | uses `rint()`; range checked |
| `double precision` | `int128` | assignment | uses `rint()`; range checked |
| `int128` | `smallint` | assignment | range checked |
| `int128` | `integer` | assignment | range checked |
| `int128` | `bigint` | assignment | range checked |
| `int128` | `numeric` | implicit | exact |
| `int128` | `real` | assignment | may lose precision |
| `int128` | `double precision` | assignment | may lose precision |
| `text` | `int128` | explicit (I/O) | parses the text representation |
| `int128` | `text` | explicit (I/O) | formats the value |

Keep the extension schema on `search_path` for native integer operators and
aggregates. When the schema is hidden, the implicit conversion to `numeric`
preserves precision but can change the result type and division semantics.
For mixed arithmetic, explicitly choose the conversion, for example
`v::double precision + f` or `v + f::numeric`.

The rounding rules match PostgreSQL's existing `bigint` casts:
`numeric` rounds half away from zero (`2.5` becomes `3`), while floating
point uses `rint()` and therefore round-half-to-even (`2.5` becomes `2`).

```sql
SELECT 2.5::numeric::int128, 2.5::float8::int128;
```

```text
 int128 | int128
--------+--------
      3 |      2
```

## Index support

### btree — `int128_ops` (default)

Supports `=`, `<`, `<=`, `>`, `>=`, `ORDER BY`, `DISTINCT`, `GROUP BY`,
`IN`, `BETWEEN`, unique constraints, primary keys, foreign keys, range
partitioning, merge joins and the `min()`/`max()` index optimisation. On
PostgreSQL 18 and later it also provides skip-scan support for multicolumn
indexes. A `<>` predicate is not a direct btree search strategy.

```sql
CREATE INDEX ledger_id_idx ON ledger (id);
SELECT * FROM ledger WHERE id = '500000000000000000000'::int128;
```

The operator class provides sort support (avoiding per-comparison fmgr
overhead), `in_range` support for `RANGE` window frames, and
`btequalimage` so btree deduplication can be used.

### hash — `int128_ops` (default)

Supports equality lookups, hash joins, hash aggregation and hash
partitioning.

```sql
CREATE INDEX ledger_id_hash ON ledger USING hash (id);
```

### GiST — `int128_gist_ops` (default)

The GiST operator class stores a bounding box `[lower, upper]` per subtree,
and supports all six comparisons including `<>`, exclusion
constraints and index-only scans (through the `fetch` support function).

```sql
CREATE INDEX ledger_id_gist ON ledger USING gist (id);

-- exclusion constraint: no two rows may share an id
ALTER TABLE ledger ADD CONSTRAINT ledger_id_excl
    EXCLUDE USING gist (id WITH =);
```

GiST is useful when you need an exclusion constraint over `int128`, or when
you want a single index type that can be combined with other GiST-indexed
columns in a multicolumn exclusion constraint. For plain lookups and range
scans, btree is smaller and faster.

No operator class returns rows in `<->` order. For
`ORDER BY id <-> value`, PostgreSQL computes the distances and sorts them as
`int128`, so distances that would be equal as floating-point values stay
distinct. A `WHERE` clause on the column can still use an index.

### SP-GiST — `int128_spgist_ops` (default)

The SP-GiST operator class is a one-dimensional binary search tree. Each
ordinary split uses a median pivot to separate values below the pivot from
values at or above it. If the median is also the smallest value on the page,
the next larger value is used, so heavily repeated values do not prevent
pruning. When all keys are equal, PostgreSQL distributes rows across
equivalent nodes and searches visit all of them.

```sql
CREATE INDEX ledger_id_spgist ON ledger USING spgist (id);
```

SP-GiST is a good choice for read-mostly tables with random insert order.
It supports equality exclusion constraints such as
`EXCLUDE USING spgist (id WITH =)`. This operator class does not provide
index-only scans. Ordered inserts can skew the tree.

### GIN — `int128_gin_ops` (default)

The GIN operator class stores each value as a single key, so equality
lookups and `= ANY(array)` are exact. Range operators use a partial-match
scan over the ordered key space; this is correct but usually slower than
btree, so GIN is mainly useful for multicolumn GIN indexes that mix
`int128` with array or `jsonb` columns.

```sql
CREATE INDEX ledger_id_gin ON ledger USING gin (id);

-- multicolumn GIN: int128 plus an array column
CREATE TABLE documents (id int128, tags text[]);
CREATE INDEX documents_gin ON documents USING gin (id, tags);
```

GiST and SP-GiST provide a direct `<>` strategy. GIN does not.

### BRIN — `int128_minmax_ops` (default) and `int128_minmax_multi_ops`

Both BRIN operator classes store 16-byte values directly. `minmax` keeps one
minimum and one maximum per range; `minmax-multi` keeps a bounded set of
values per range and is more robust when the data is not physically sorted.

```sql
CREATE INDEX ledger_id_brin ON ledger USING brin (id)
    WITH (pages_per_range = 32);

CREATE INDEX ledger_id_brin_multi ON ledger
    USING brin (id int128_minmax_multi_ops)
    WITH (pages_per_range = 32);
```

BRIN is a good fit for append-only tables with naturally increasing keys,
where it is orders of magnitude smaller than a btree index.

### Not provided

No operator class supports nearest-neighbour (KNN) ordering by `<->`.

## Aggregates

| Aggregate | Result | Notes |
| --- | --- | --- |
| `sum(int128)` | `int128` | overflow checked; parallel safe |
| `avg(int128)` | `numeric` | numeric accumulator; parallel safe |
| `min(int128)` | `int128` | uses the btree opclass; parallel safe |
| `max(int128)` | `int128` | uses the btree opclass; parallel safe |
| `stddev_samp(int128)` | `numeric` | sample standard deviation; parallel safe |
| `stddev_pop(int128)` | `numeric` | population standard deviation; parallel safe |
| `stddev(int128)` | `numeric` | alias for `stddev_samp()` |
| `variance(int128)` | `numeric` | alias for `var_samp()` |
| `var_samp(int128)` | `numeric` | sample variance; parallel safe |
| `var_pop(int128)` | `numeric` | population variance; parallel safe |
| `bit_and(int128)` | `int128` | bitwise AND; parallel safe |
| `bit_or(int128)` | `int128` | bitwise OR; parallel safe |
| `bit_xor(int128)` | `int128` | bitwise XOR; parallel safe |

`sum()`, `avg()` and the statistical aggregates use PostgreSQL's `numeric`
accumulators. Intermediate totals can exceed the `int128` range. Only the
final result of `sum()` must fit in `int128`. The other aggregates use
PostgreSQL's `numeric` rounding rules.

```sql
SELECT sum(amount), avg(amount), min(amount), max(amount) FROM ledger;
```

## Window functions

The btree operator class provides `in_range` support, so `RANGE` frames with
`int128` offsets work:

```sql
SELECT id,
       count(*) OVER (ORDER BY id RANGE BETWEEN 100 PRECEDING AND CURRENT ROW)
FROM ledger;
```

## Range types

The range and multirange types represent discrete sets of integers. A finite range normally uses an inclusive lower bound and an
exclusive upper bound. For example, `[1,1]` becomes `[1,2)`, `(1,2)` becomes
`empty`, and adjacent multirange members merge. An inclusive minimum or
maximum becomes unbounded on that side. An exclusive lower bound at the
maximum or an exclusive upper bound at the minimum produces an empty range.

```sql
SELECT '[1,10)'::int128range @> 5::int128;
SELECT '{[1,10)}'::int128multirange;

CREATE TABLE windows (span int128range);
CREATE INDEX windows_span_idx ON windows USING gist (span);

SELECT * FROM windows WHERE span && '[100,200)'::int128range;
```

## Performance notes

- Arithmetic uses native `__int128` operations. The compiler's overflow
  built-ins check addition, subtraction and multiplication. The instruction
  sequence depends on the operation, compiler and target architecture.
- Values are loaded and stored with `memcpy()`. PostgreSQL has no 16-byte
  `typalign`, so a value in a tuple may be only 8-byte aligned. No code path
  depends on 16-byte alignment.
- The btree comparator and sort support function avoid fmgr call overhead
  during sorting.
- Text output formats directly into a stack buffer; no `snprintf` with
  `long long` pairs is involved.
- The type is pass-by-reference, so each value costs a pointer indirection
  and 16 bytes of storage. If your values fit in `bigint`, `bigint` remains
  faster and smaller.

## Limitations

- No typmod support (`int128(10)` is not a thing).
- `<->` returns `int128` and raises an overflow error for distances above
  2^127 − 1. Use `abs(a::numeric - b::numeric)` for the full unsigned span.
- There are no cross-type index operators with the built-in integer types. In
  `bigint_column = value`, where `value` is an `int128`, the column is converted
  to `int128` and its `bigint` index cannot serve as an index condition. Cast
  the value instead: `bigint_column = value::bigint`. The same applies to joins
  between `bigint` and `int128` columns.
- The planner assumes that `generate_series()` over `int128` returns 1000 rows.
- GIN range scans are correct but not selective; prefer btree for range
  predicates. GIN does not support `<>`.
- Integer literals larger than `bigint` are typed as `numeric` by the
  parser. A comparison such as `WHERE id = 500000000000000000000` therefore
  becomes a `numeric` comparison and cannot use an `int128` index. Cast the
  literal explicitly:

  ```sql
  SELECT * FROM ledger WHERE id = '500000000000000000000'::int128;
  ```

  This is the same behaviour PostgreSQL has for `bigint` columns compared
  with out-of-range literals.
- `to_jsonb()` and `row_to_json()` render `int128` values as JSON strings,
  because PostgreSQL's JSON categorisation only recognises the built-in
  numeric types. Cast to `numeric` for a JSON number:
  `to_jsonb(v::numeric)`.

## Backing up custom type comments

PostgreSQL recreates extension members from the installation script during
restore. If you have customized type comments, save them separately alongside
the dump. In `psql`, run this query in the source database.

```sql
\pset format unaligned
\pset tuples_only on
SELECT format('COMMENT ON TYPE %I.%I IS %L;', n.nspname, t.typname, d.description)
FROM pg_extension e
JOIN pg_namespace n ON n.oid = e.extnamespace
JOIN pg_type t ON t.typnamespace = n.oid
JOIN pg_description d ON d.classoid = 'pg_type'::regclass
                     AND d.objoid = t.oid AND d.objsubid = 0
WHERE e.extname = 'int128'
  AND t.typname IN ('int128', 'int128range', 'int128multirange')
\g type-comments.sql
```

After restoring into the same schema, run
`psql -X -v ON_ERROR_STOP=1 -d target_db -f type-comments.sql`.

## Regression tests

The extension ships with a pg_regress suite covering I/O, arithmetic,
overflow, bitwise operations, comparisons, hashing, binary output, casts,
aggregates, window frames, range types, type integration, opclass
validation, mathematical functions, and the btree, hash, GiST, SP-GiST, GIN
and BRIN operator classes. The suite is split into eleven files.

| File | Coverage |
| --- | --- |
| `int128_compat` | Custom schema, built-in calls, prepared statements and independent views |
| `int128` | I/O, arithmetic, bitwise, comparisons, hashing, binary output, aggregates, window frames, type integration, opclass validation, range types |
| `int128_casts` | Every cast in both directions, rounding and range errors |
| `int128_index` | btree, hash, BRIN minmax and minmax-multi, joins, primary/foreign keys, partitioning, btree skip support |
| `int128_gist` | GiST scans, index-only scans, exact distance ordering, exclusion constraints, extreme values |
| `int128_spgist` | SP-GiST scans, exact distance ordering, extreme values, all-same split path, pruning on skewed data |
| `int128_gin` | GIN equality, ranges, `= ANY`, pending list, multicolumn GIN |
| `int128_math` | Rounding, powers, roots, logs, trigonometry, `bit_count`, `width_bucket` (both forms), `random`, `to_char`, `generate_series`, `scale`, `int128_inc`/`dec`, `pg_size_pretty`, `int128_dist`, statistical aggregates |
| `int128_resolution` | Fractional prepared parameters, mixed floating-point comparisons, precision boundaries, NaN and infinities |
| `int128_properties` | Generated input, arithmetic, binary, range and aggregate checks against built-in types |
| `int128_scans` | Multicolumn scans in both directions, skip scan execution on PostgreSQL 18+, indexed row sets after writes |

With a running server and the extension installed:

```sh
make installcheck PG_CONFIG=/path/to/pg_config
```

The suite creates and drops its own tables in the `contrib_regression`
database.

## License

This extension is distributed under the **PostgreSQL License**, the same
license as PostgreSQL itself. The full text is in the `LICENSE` file.

---

Implemented by **Hans-Jürgen Schönig**, <hs@cybertec.at>

**CYBERTEC PostgreSQL International GmbH** — <https://www.cybertec-postgresql.com>
