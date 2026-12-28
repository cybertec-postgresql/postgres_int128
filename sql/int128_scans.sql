CREATE EXTENSION IF NOT EXISTS int128;
\pset format unaligned
-- Widely spaced leading keys exercise forward and backward skip scans.
CREATE TEMP TABLE skip_keys AS
SELECT k, n FROM unnest(ARRAY['-170141183460469231731687303715884105728',
 '-9007199254740993', '-1', '0', '1', '9007199254740993',
 '170141183460469231731687303715884105727']::int128[]) k
CROSS JOIN generate_series(1,3000) n;
CREATE INDEX skip_keys_idx ON skip_keys(k,n);
ANALYZE skip_keys;
SET enable_seqscan = off;
SET enable_bitmapscan = off;
DO $$
DECLARE
    direction text;
    plan json;
BEGIN
    FOREACH direction IN ARRAY ARRAY['ASC','DESC'] LOOP
        EXECUTE 'EXPLAIN (ANALYZE, COSTS OFF, TIMING OFF, FORMAT JSON)
                 SELECT k FROM skip_keys WHERE n=42 ORDER BY k ' || direction INTO plan;
        plan := plan->0->'Plan';
        IF plan->>'Index Name' IS DISTINCT FROM 'skip_keys_idx'
           OR (plan->>'Actual Rows')::numeric <> 7
           OR (current_setting('server_version_num')::int >= 180000 AND
               coalesce((plan->>'Index Searches')::int,0) < 2) THEN
            RAISE EXCEPTION 'expected multicolumn btree scan, got %', plan;
        END IF;
    END LOOP;
END
$$;
SELECT k FROM skip_keys WHERE n=42 ORDER BY k;
SELECT k FROM skip_keys WHERE n=3000 ORDER BY k DESC;
SELECT count(*) FROM skip_keys WHERE n=0;
-- An uncast integer must still use the native int128 index condition.
EXPLAIN (COSTS OFF) SELECT k FROM skip_keys WHERE k=1;
SELECT count(*) FROM skip_keys WHERE k=9007199254740993::bigint;
SELECT count(*) FROM skip_keys WHERE k=9007199254740992::float8;
RESET enable_seqscan;
RESET enable_bitmapscan;
DROP TABLE skip_keys;

-- Compare every supported strategy with a numeric reference after mutations.
-- Check the plan too, so a sequential scan cannot conceal a broken opclass.
CREATE TEMP TABLE scan_source AS
SELECT n AS id, CASE WHEN n%37 = 0 THEN NULL
                     WHEN n%13 = 0 THEN 0::int128
                     ELSE ((n%499 - 249)*1e32::numeric)::int128 END v
FROM generate_series(1,4000) n;
CREATE TEMP TABLE indexed_data (LIKE scan_source);
SET enable_seqscan = off;
SET jit = off;
DO $$
DECLARE
    spec text;
    op text;
    pivot int128;
    query text;
    plan json;
    actual integer[];
    reference integer[];
BEGIN
    FOREACH spec IN ARRAY ARRAY['btree (v)', 'hash (v)', 'gist (v)', 'spgist (v)',
                               'gin (v)', 'brin (v) WITH (pages_per_range=1)',
                               'brin (v int128_minmax_multi_ops) WITH (pages_per_range=1)']
    LOOP
        EXECUTE 'CREATE INDEX trial_idx ON indexed_data USING ' || spec;
        INSERT INTO indexed_data SELECT * FROM scan_source;
        INSERT INTO indexed_data VALUES
          (-1,'-170141183460469231731687303715884105728'),
          (-2,'170141183460469231731687303715884105727'), (-3,NULL), (-4,0);
        UPDATE indexed_data SET v = -v WHERE id BETWEEN 10 AND 50;
        DELETE FROM indexed_data WHERE id = -4;
        ANALYZE indexed_data;
        FOREACH op IN ARRAY ARRAY['=','<>','<','<=','>','>='] LOOP
            CONTINUE WHEN spec LIKE 'hash%' AND op <> '=';
            CONTINUE WHEN op = '<>' AND spec NOT LIKE 'gist%' AND spec NOT LIKE 'spgist%';
            FOREACH pivot IN ARRAY ARRAY['-170141183460469231731687303715884105728',
                  '-100000000000000000000000000000000','-1','0','1',
                  '170141183460469231731687303715884105727']::int128[] LOOP
                query := 'SELECT array_agg(id ORDER BY id) FROM indexed_data WHERE v ' || op || ' $1';
                EXECUTE 'EXPLAIN (FORMAT JSON) ' || query INTO plan USING pivot;
                IF position('trial_idx' in plan::text) = 0 THEN
                    RAISE EXCEPTION 'missing index scan for % % %',spec,op,pivot;
                END IF;
                EXECUTE query INTO actual USING pivot;
                EXECUTE 'SELECT array_agg(id ORDER BY id) FROM indexed_data WHERE v::numeric '
                        || op || ' $1' INTO reference USING pivot::numeric;
                IF actual IS DISTINCT FROM reference THEN
                    RAISE EXCEPTION 'wrong rows for % % %',spec,op,pivot;
                END IF;
            END LOOP;
        END LOOP;
        DROP INDEX trial_idx;
        TRUNCATE indexed_data;
    END LOOP;
END
$$;
RESET jit;
RESET enable_seqscan;
DROP TABLE indexed_data, scan_source;
