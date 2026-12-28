-- A fresh install must coexist with application functions in the same schema.
BEGIN;
CREATE SCHEMA int128_test;
SET LOCAL search_path = int128_test, pg_catalog;
CREATE FUNCTION round(integer, integer) RETURNS numeric
LANGUAGE SQL IMMUTABLE RETURN pg_catalog.round($1::numeric, $2);
CREATE EXTENSION int128 SCHEMA int128_test;
SELECT extversion FROM pg_extension WHERE extname = 'int128';
DROP FUNCTION round(integer, integer);

-- No extension dependency for plain integer, unknown or numeric arguments.
CREATE VIEW ordinary_calls AS
SELECT round(42,1), trunc(9,1), log(2,8), div(7,3), scale(1), min_scale(1),
       trim_scale(1), factorial(5), width_bucket(1, ARRAY[0,1,2]);
-- Mixed comparisons and atan2 must leave ordinary built-in calls independent.
CREATE VIEW ordinary_comparisons AS
SELECT 1::bigint = 1::float8 AS a, 2::real > 1 AS b, 3.5 > 3::bigint AS c,
       1::smallint < 2::real AS d, 1::real <= 1::float8 AS e, 2::numeric <> 1 AS f;
CREATE VIEW ordinary_angles AS SELECT atan2(3, 4.0) AS a, atan2(3.0, 4) AS b;
SELECT round('12.34',1), trunc('12.34',1), log(2,'8'), div('7.5',2),
       scale('12.3'), min_scale('12.3'), trim_scale('12.30'), factorial('5');
SELECT round(NULL, 2) IS NULL, div(7, NULL) IS NULL, log(NULL, 8) IS NULL;
PREPARE amount AS SELECT div($1, 2);
EXECUTE amount(7.5);
DEALLOCATE amount;

-- With the extension schema hidden, resolution must stay exact.
SET LOCAL search_path = pg_catalog;
SELECT a = b AS equal, a - b AS difference
FROM (VALUES (9007199254740993::int128_test.int128, 9007199254740992::int128_test.int128)) t(a,b);
SELECT sum(v), pg_typeof(sum(v)) FROM (VALUES (9007199254740993::int128_test.int128),
                                             ((-9007199254740992)::int128_test.int128)) s(v);
SET LOCAL search_path = int128_test, pg_catalog;
SELECT count(*) AS ordering_operators FROM pg_amop
WHERE amoplefttype = 'int128'::regtype AND amoppurpose = 'o';
DROP EXTENSION int128;
DO $$ BEGIN
    IF NOT (SELECT a AND b AND c AND d AND e AND f FROM ordinary_comparisons) THEN
        RAISE EXCEPTION 'unexpected comparison result';
    END IF;
END $$;
SELECT a = b AS same_angle FROM ordinary_angles;
SELECT * FROM ordinary_calls;
ROLLBACK;
