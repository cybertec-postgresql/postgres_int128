-- int128: SP-GiST index support
CREATE EXTENSION IF NOT EXISTS int128;

CREATE TABLE int128_spgist (v int128);
INSERT INTO int128_spgist
SELECT g::int128 * 1000000000000000000 FROM generate_series(1, 5000) g;
INSERT INTO int128_spgist VALUES (NULL);
CREATE INDEX int128_spgist_idx ON int128_spgist USING spgist (v);
ANALYZE int128_spgist;

SET enable_seqscan = off;

EXPLAIN (COSTS OFF)
SELECT * FROM int128_spgist WHERE v = '500000000000000000000'::int128;
SELECT * FROM int128_spgist WHERE v = '500000000000000000000'::int128;

EXPLAIN (COSTS OFF)
SELECT * FROM int128_spgist WHERE v > '4990000000000000000000'::int128
ORDER BY v LIMIT 3;
SELECT * FROM int128_spgist WHERE v > '4990000000000000000000'::int128
ORDER BY v LIMIT 3;

EXPLAIN (COSTS OFF)
SELECT count(*) FROM int128_spgist
WHERE v <> '500000000000000000000'::int128;
SELECT count(*) FROM int128_spgist
WHERE v <> '500000000000000000000'::int128;

RESET enable_seqscan;

--
-- Extreme values
--
CREATE TABLE int128_spgist_extreme (v int128);
INSERT INTO int128_spgist_extreme VALUES
    ('-170141183460469231731687303715884105728'),
    ('170141183460469231731687303715884105727'),
    (0), (-1), (1), (NULL);
CREATE INDEX int128_spgist_extreme_idx ON int128_spgist_extreme USING spgist (v);

SET enable_seqscan = off;
SELECT * FROM int128_spgist_extreme WHERE v = 0::int128;
SELECT * FROM int128_spgist_extreme WHERE v < 0::int128 ORDER BY v;
SELECT * FROM int128_spgist_extreme WHERE v > 0::int128 ORDER BY v;
RESET enable_seqscan;

--
-- All-same tuples (exercises the allTheSame split path)
--
CREATE TABLE int128_spgist_same (v int128);
INSERT INTO int128_spgist_same SELECT 5::int128 FROM generate_series(1, 1000);
CREATE INDEX int128_spgist_same_idx ON int128_spgist_same USING spgist (v);

SET enable_seqscan = off;
SELECT count(*) FROM int128_spgist_same WHERE v = 5::int128;
INSERT INTO int128_spgist_same VALUES (4), (6);
SELECT count(*) FROM int128_spgist_same WHERE v < 5::int128;
SELECT count(*) FROM int128_spgist_same WHERE v = 5::int128;
SELECT count(*) FROM int128_spgist_same WHERE v > 5::int128;
-- Reversing insertion order used to hide the 6 in an allTheSame subtree.
TRUNCATE int128_spgist_same;
INSERT INTO int128_spgist_same SELECT 5::int128 FROM generate_series(1, 1000);
INSERT INTO int128_spgist_same VALUES (6), (4);
SELECT count(*) FROM int128_spgist_same WHERE v > 5::int128;
SELECT count(*) FROM int128_spgist_same WHERE v = 6::int128;
SELECT count(*) FROM int128_spgist_same WHERE v < 5::int128;
RESET enable_seqscan;

--
-- Skewed data: the median equals the smallest value on a page. Splits must
-- still separate the other keys, so a point lookup reads only a few pages.
--
CREATE TABLE int128_spgist_skew (v int128);
INSERT INTO int128_spgist_skew
SELECT CASE WHEN g % 10 < 7 THEN 0 ELSE g END FROM generate_series(1, 50000) g;
CREATE INDEX int128_spgist_skew_idx ON int128_spgist_skew USING spgist (v);

SET enable_seqscan = off;
SET enable_bitmapscan = off;
DO $$
DECLARE
    plan json;
    pages bigint;
BEGIN
    EXECUTE 'EXPLAIN (ANALYZE, BUFFERS, TIMING OFF, COSTS OFF, FORMAT JSON)
             SELECT * FROM int128_spgist_skew WHERE v = 49999' INTO plan;
    plan := plan->0->'Plan';
    pages := (plan->>'Shared Hit Blocks')::bigint +
             (plan->>'Shared Read Blocks')::bigint;
    IF plan->>'Index Name' IS DISTINCT FROM 'int128_spgist_skew_idx'
       OR (plan->>'Actual Rows')::numeric <> 1
       OR pages > 50 THEN
        RAISE EXCEPTION 'skewed SP-GiST lookup is not pruned: %', plan;
    END IF;
END
$$;
SELECT count(*) FROM int128_spgist_skew WHERE v = 0;
SELECT count(*) FROM int128_spgist_skew WHERE v > 0;
RESET enable_bitmapscan;
RESET enable_seqscan;
DROP TABLE int128_spgist_skew;

--
-- Exact distance ordering, including values indistinguishable as float8
--
SET enable_seqscan = off;
SELECT v FROM int128_spgist WHERE v IS NOT NULL
ORDER BY v <-> '500300000000000000000'::int128 LIMIT 3;
INSERT INTO int128_spgist VALUES
    ('100000000000000000103'), ('100000000000000000102'), ('100000000000000000101');
SELECT v FROM int128_spgist WHERE v IS NOT NULL
ORDER BY v <-> '100000000000000000100'::int128 LIMIT 1;
-- Even after exact subtraction, distinct distances can round to the same float8.
SELECT v FROM int128_spgist WHERE v > '100000000000000000100'::int128
ORDER BY v <-> 0::int128 LIMIT 1;
RESET enable_seqscan;

DROP TABLE int128_spgist, int128_spgist_extreme, int128_spgist_same;

-- SP-GiST supports exclusion constraints on the equality strategy.
CREATE TABLE int128_spgist_excl (v int128, EXCLUDE USING spgist (v WITH =));
INSERT INTO int128_spgist_excl VALUES (1);
INSERT INTO int128_spgist_excl VALUES (1);
DROP TABLE int128_spgist_excl;
