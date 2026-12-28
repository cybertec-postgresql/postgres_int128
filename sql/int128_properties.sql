-- Deterministic reference checks over generated inputs.
CREATE EXTENSION IF NOT EXISTS int128;
\pset format unaligned

-- Cross-check PostgreSQL's native integer grammar, including bad separators.
WITH inputs(s) AS (
 SELECT prefix || digits || suffix
 FROM unnest(ARRAY['','+','-','  -','0','0b','0B','0o','0O','0x','0X','-0x','+0b',' -0O']) prefix
 CROSS JOIN unnest(ARRAY['','_','0','1','_0','_1','0_','0__1','1_0','1_2','9','8','7','2',
                         'ab','A_F','_FF','1_e','1e2','_ 1','+1','-1','1.0',' 1','1 2']) digits
 CROSS JOIN unnest(ARRAY['',' ',E'\t','_','g']) suffix
)
SELECT count(*), count(*) FILTER (WHERE pg_input_is_valid(s,'int128') <>
                                         pg_input_is_valid(s,'bigint')) AS syntax_errors,
       count(*) FILTER (WHERE CASE WHEN pg_input_is_valid(s,'bigint')
                                   THEN s::int128::bigint <> s::bigint ELSE false END) AS value_errors
FROM inputs;

WITH limits(prefix,largest,overflow) AS (VALUES
 ('0b',repeat('1',127),'1'||repeat('0',127)),
 ('0o','1'||repeat('7',42),'2'||repeat('0',42)),
 ('0x','7'||repeat('f',31),'8'||repeat('0',31)),
 ('','170_141_183_460_469_231_731_687_303_715_884_105_727',
     '170_141_183_460_469_231_731_687_303_715_884_105_728'))
SELECT prefix,
       (prefix||largest)::int128::numeric = 170141183460469231731687303715884105727 AS max_ok,
       ('-'||prefix||overflow)::int128::numeric = -170141183460469231731687303715884105728 AS min_ok,
       (pg_input_error_info(prefix||overflow,'int128')).sql_error_code AS positive_overflow,
       (pg_input_error_info('-'||prefix||overflow||'1','int128')).sql_error_code AS negative_overflow
FROM limits ORDER BY prefix;
SELECT '0x_7fff_FFFF'::int128, ' -0B1_01 '::int128, '+0O7_7'::int128, '1_000'::int128;

-- Wide products, signed remainders and division checked against numeric.
WITH operands AS (
 SELECT n, (n::numeric * 12345678901234567 + 314159)::int128 v
 FROM generate_series(-64,64) n
), pairs AS (
 SELECT a.v x, b.v y, a.v::numeric u, b.v::numeric w
 FROM operands a CROSS JOIN operands b
)
SELECT count(*), bool_and((x+y)::numeric = u+w) AS add_ok,
       bool_and((x-y)::numeric = u-w) AS subtract_ok,
       bool_and((x*y)::numeric = u*w) AS multiply_ok,
       bool_and((x/y)::numeric = div(u,w)) AS divide_ok,
       bool_and((x%y)::numeric = mod(u,w)) AS remainder_ok,
       bool_and(gcd(x,y)::numeric = gcd(u,w)) AS gcd_ok,
       bool_and(lcm(x,y)::numeric = lcm(u,w)) AS lcm_ok,
       bool_and((x <-> y)::numeric = abs(u-w)) AS distance_ok,
       bool_and((x & y) + (x | y) = x+y AND (x # y) # y = x) AS bits_ok
FROM pairs;

-- Cover every bit position, sign extension, binary representation and shifts.
WITH bits AS (SELECT n, 1::int128 << n AS v FROM generate_series(0,127) n)
SELECT count(*), bool_and(bit_count(v)=1 AND bit_count(~v)=127) AS counts_ok,
       bool_and(encode(int128_send(v),'hex') =
                lpad(to_hex(1 << (n%4)) || repeat('0',n/4),32,'0')) AS bytes_ok,
       bool_and(v::text::int128 = v AND v::numeric::int128 = v) AS casts_ok,
       bool_and((v >> n) = CASE WHEN n=127 THEN -1 ELSE 1 END) AS shift_ok,
       bool_and((1::int128 >> -n) = v AND (v << -n) = (v >> n)) AS reverse_ok
FROM bits;

-- Round and truncate across every decimal position and both signs.
WITH inputs AS (
 SELECT ((n::numeric * 12345678901234567890123456789012345) + 5)::int128 v, s
 FROM generate_series(-100,100) n CROSS JOIN generate_series(-40,2) s
)
SELECT count(*), bool_and(int128_round(v,s)::numeric = round(v::numeric,s)) AS round_ok,
       bool_and(int128_trunc(v,s)::numeric = trunc(v::numeric,s)) AS trunc_ok FROM inputs;

-- Check canonicalized ranges against inequalities, including equal bounds.
WITH cases AS (
 SELECT a,b,flags,k,int128range(a::int128,b::int128,flags) r
 FROM generate_series(-6,6) a CROSS JOIN generate_series(-6,6) b
 CROSS JOIN unnest(ARRAY['()','(]','[)','[]']) flags CROSS JOIN generate_series(-7,7) k
 WHERE a <= b
)
SELECT count(*), bool_and((r @> k::int128) =
   ((k>a OR (k=a AND left(flags,1)='[')) AND
    (k<b OR (k=b AND right(flags,1)=']')))) AS membership_ok,
    bool_and(r::text::int128range=r) AS canonical_ok FROM cases;

-- Widely separated groups and nulls exercise all numeric aggregate states.
WITH inputs AS (
 SELECT n%13 g, CASE WHEN n%11<>0 THEN
    ((n%13 - 6) * 1e30::numeric + n*n)::int128 END v
 FROM generate_series(1,10000) n
), groups AS (
 SELECT g, sum(v)::numeric = sum(v::numeric) AND avg(v) = avg(v::numeric)
        AND min(v)::numeric = min(v::numeric) AND max(v)::numeric = max(v::numeric)
        AND var_pop(v) = var_pop(v::numeric) AND var_samp(v) = var_samp(v::numeric)
        AND stddev_pop(v) = stddev_pop(v::numeric) AND stddev_samp(v) = stddev_samp(v::numeric) ok
 FROM inputs GROUP BY g
)
SELECT count(*), bool_and(ok) AS aggregates_ok FROM groups;
