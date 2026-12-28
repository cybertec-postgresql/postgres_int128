-- int128: mathematical and statistical functions
CREATE EXTENSION IF NOT EXISTS int128;

SET extra_float_digits = 0;

--
-- Rounding and truncation
--
SELECT int128_round(12345::int128, -2), int128_round(12355::int128, -2),
       int128_round((-12355)::int128, -2), int128_round(123::int128, 2);
SELECT int128_trunc(12355::int128, -2), int128_trunc((-12355)::int128, -2),
       int128_trunc(123::int128, 2);
SELECT round(123::int128), trunc(123::int128), ceil(123::int128),
       ceiling(123::int128), floor(123::int128);
SELECT sign((-5)::int128), sign(0::int128), sign(5::int128);
SELECT int128_round(5::int128, -1), int128_round((-5)::int128, -1),
       int128_round(4::int128, -1), int128_round((-4)::int128, -1);
SELECT int128_round('170141183460469231731687303715884105727'::int128, -1);
SELECT int128_round('-170141183460469231731687303715884105728'::int128, -1);
SELECT int128_trunc('-170141183460469231731687303715884105728'::int128, -1);

--
-- Powers, roots and logarithms
--
SELECT power(2::int128, 10::int128), pow(2::int128, 10::int128),
       power(2::int128, (-1)::int128);
SELECT sqrt(144::int128), sqrt(2::int128);
SELECT cbrt(27::int128);
SELECT exp(1::int128), ln(1::int128), log(100::int128),
       log10(1000::int128), log(2::int128, 8::int128);
SELECT int128_factorial(5::int128), int128_factorial(0::int128);
SELECT int128_factorial((-1)::int128);

--
-- Trigonometric functions
--
SELECT sin(0::int128), cos(0::int128), tan(0::int128), cot(1::int128);
SELECT asin(1::int128), acos(1::int128), atan(1::int128),
       atan2(1::int128, 1::int128);
SELECT sinh(0::int128), cosh(0::int128), tanh(0::int128),
       asinh(0::int128), acosh(1::int128), atanh(0::int128);
SELECT degrees(1::int128), radians(180::int128);

-- Reference values computed at high precision, including a near-pole angle.
-- Compare relative errors so that small nonzero values cannot round to zero.
WITH angles(v, s, c, t, ct) AS (VALUES
    ('9007199254740993'::int128,
     -0.9034039880133538, 0.4287904318447045, -2.106866014073142, -0.47463863070567525),
    ('-170141183460469231731687303715884105728',
     -0.6233855129558702, 0.78191463871496, -0.7972552016424389, -1.2543035127771924),
    ('170141183460469231731687303715884105727',
     -0.32114185098033826, 0.9470311037916982, -0.3391038052441562, -2.948949509074355),
    ('30364169484902872850253606297724205522',
     1.0, -6.031931787341501e-39, -1.657843681353594e38, -6.031931787341501e-39)
)
SELECT bool_and(abs(sin(v) / s::float8 - 1) < 1e-14) AS sin_ok,
       bool_and(abs(cos(v) / c::float8 - 1) < 1e-14) AS cos_ok,
       bool_and(abs(tan(v) / t::float8 - 1) < 1e-14) AS tan_ok,
       bool_and(abs(cot(v) / ct::float8 - 1) < 1e-14) AS cot_ok
FROM angles;

SELECT atan2(3::int128, 4.0) = atan2(3::int128, 4::int128) AS numeric_x,
       atan2(3.0, 4::int128) = atan2(3::int128, 4::int128) AS numeric_y,
       atan2(3::real, 4::int128) = pg_catalog.atan2(3, 4) AS real_y,
       atan2(3::int128, 4::float8) = pg_catalog.atan2(3, 4) AS float_x,
       atan2(NULL::numeric, 4::int128) IS NULL AS null_ok;

--
-- Integer utilities
--
SELECT pg_typeof(bit_count(1::int128)) AS count_type;
SELECT bit_count(0::int128), bit_count(1::int128),
       bit_count(255::int128), bit_count((-1)::int128);
SELECT width_bucket(5::int128, 0::int128, 10::int128, 2),
       width_bucket((-1)::int128, 0::int128, 10::int128, 2),
       width_bucket(10::int128, 0::int128, 10::int128, 2);
SELECT width_bucket(0::int128, 0::int128, 10::int128, 0);
SELECT width_bucket(0::int128, 10::int128, 10::int128, 2);
SELECT width_bucket(5::int128, ARRAY[0,10,20]::int128[]),
       width_bucket((-1)::int128, ARRAY[0,10,20]::int128[]),
       width_bucket(25::int128, ARRAY[0,10,20]::int128[]);
SELECT width_bucket(5::int128, ARRAY[0,NULL,20]::int128[]);
SELECT width_bucket(5::int128, ARRAY[[0,10],[20,30]]::int128[]);
SELECT random(5::int128, 5::int128);
SELECT random(1::int128, 10::int128) BETWEEN 1 AND 10 AS in_range;
SELECT random(10::int128, 1::int128);
SELECT to_char(12345::int128, 'FM999,999');

--
-- Series and utility functions
--
SELECT generate_series(1::int128, 5::int128);
SELECT generate_series(1::int128, 10::int128, 3::int128);
SELECT generate_series(5::int128, 1::int128, (-2)::int128);
SELECT generate_series(1::int128, 5::int128, 0::int128);
SELECT scale(123::int128), min_scale(123::int128), trim_scale(123::int128);
SELECT int128_inc(5::int128), int128_dec(5::int128);
SELECT int128_inc('170141183460469231731687303715884105727'::int128);
SELECT int128_dec('-170141183460469231731687303715884105728'::int128);
SELECT pg_size_pretty(1024::int128), pg_size_pretty(1048576::int128);
SELECT int128_dist(10::int128, 3::int128), 10::int128 <-> 3::int128;

--
-- Statistical aggregates
--
SELECT stddev_samp(v), stddev_pop(v), var_samp(v), var_pop(v)
FROM (VALUES (1::int128), (2::int128), (3::int128), (4::int128)) s(v);
SELECT stddev_samp(v), stddev_pop(v), var_samp(v), var_pop(v)
FROM (VALUES (1::int128)) s(v);
SELECT stddev_samp(v), stddev_pop(v), var_samp(v), var_pop(v)
FROM (VALUES (1::int128), (NULL)) s(v);
SELECT stddev_samp(v), stddev_pop(v), var_samp(v), var_pop(v)
FROM (VALUES (1::int128)) s(v) WHERE false;

--
-- Bitwise aggregates
--
SELECT bit_and(v), bit_or(v), bit_xor(v)
FROM (VALUES (12::int128), (10::int128)) s(v);
SELECT bit_and(v), bit_or(v), bit_xor(v)
FROM (VALUES (12::int128), (NULL)) s(v);
SELECT bit_and(v), bit_or(v), bit_xor(v)
FROM (VALUES (12::int128)) s(v) WHERE false;

-- Bucket boundaries, reversed bounds, and an unrepresentable overflow bucket.
SELECT width_bucket('99999999999999999999'::int128, 0::int128, '100000000000000000000'::int128, 10);
SELECT width_bucket(v::int128, 10::int128, 0::int128, 10)
FROM (VALUES (11), (10), (5), (0), (-1)) s(v);
SELECT width_bucket(10::int128, 0::int128, 10::int128, 2147483647);

-- Re-seeding must reproduce the same sequence even for full-width bounds.
DO $$
DECLARE
    lo int128 := '-170141183460469231731687303715884105728';
    hi int128 := '170141183460469231731687303715884105727';
    draws int128[];
BEGIN
    PERFORM setseed(0.5);
    draws := ARRAY(SELECT random(lo, hi) FROM generate_series(1, 8));
    PERFORM setseed(0.5);
    IF draws IS DISTINCT FROM ARRAY(SELECT random(lo, hi) FROM generate_series(1, 8)) THEN
        RAISE EXCEPTION 'setseed did not reproduce the sequence';
    END IF;
END
$$;
SELECT provolatile FROM pg_proc WHERE oid = 'to_char(int128,text)'::regprocedure;

-- Large common offsets must not affect variance or overflow the average.
SELECT avg(v) = avg(v::numeric) AS avg_ok,
       var_pop(v) = var_pop(v::numeric) AS pop_ok,
       var_samp(v) = var_samp(v::numeric) AS samp_ok,
       stddev_pop(v) = stddev_pop(v::numeric) AS stdpop_ok,
       stddev_samp(v) = stddev_samp(v::numeric) AS stdsamp_ok
FROM (VALUES ('170141183460469231731687303715884105726'::int128),
             ('170141183460469231731687303715884105726'),
             ('170141183460469231731687303715884105727'), (NULL)) s(v);
SELECT avg(v) FROM (VALUES ('-170141183460469231731687303715884105728'::int128),
                           ('-170141183460469231731687303715884105728')) s(v);

-- Ordinary integer calls retain their built-in results and return types.
SELECT round(42,1), trunc(9,1), log(2,8), div(7,3), scale(1), min_scale(1),
       trim_scale(1), factorial(5), width_bucket(1, ARRAY[0,1,2]);
SELECT pg_typeof(round(42::smallint, 1)), pg_typeof(trunc(9::bigint, 1)),
       pg_typeof(div(7::bigint, 3::smallint)), log(2::smallint, 8::bigint),
       factorial(5::smallint), width_bucket(1::bigint, ARRAY[0,1,2]::bigint[]);
SELECT pg_typeof(round(42::int128, 1)), pg_typeof(div(7::int128, 3)),
       width_bucket(5::int128, ARRAY[0,10,20]);
SELECT variance(v), stddev(v), variance(v) = var_samp(v) AS same_var,
       stddev(v) = stddev_samp(v) AS same_stddev
FROM (VALUES (9007199254740992::int128), (9007199254740993::int128)) s(v);
