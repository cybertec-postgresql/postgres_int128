-- Exercise inferred parameters separately from explicitly typed SQL literals.
CREATE EXTENSION IF NOT EXISTS int128;
\pset format unaligned
PREPARE exponent AS SELECT 4::int128 ^ $1, power(4::int128,$2), pow(4::int128,$3);
PREPARE base AS SELECT $1 ^ 3::int128, power($2,3::int128), pow($3,3::int128);
PREPARE bucket AS SELECT width_bucket(1::int128,0,$1,10);
PREPARE bounds AS SELECT width_bucket(1::int128,$1,$2,10);
PREPARE operand AS SELECT width_bucket($1,0::int128,1::int128,10);
SELECT name, parameter_types FROM pg_prepared_statements
WHERE name IN ('base','exponent','bucket','bounds','operand') ORDER BY name;
EXECUTE exponent(0.5,-0.5,'1.5');
EXECUTE exponent(NULL,0,2);
EXECUTE base(0.5,'1.5',-0.5);
EXECUTE bucket(1.4);
EXECUTE bucket('1.4');
EXECUTE bounds(0.1,1.4);
EXECUTE bounds(1.4,0.1);
EXECUTE operand(0.55);
EXECUTE operand(NULL);
DEALLOCATE ALL;

-- Exact integers above the float8 precision boundary must still use numeric.
SELECT 9007199254740993::int128 ^ 1 = 9007199254740993::numeric AS exact,
       pow(4::int128,'0.5') = 2 AS root, 4::int128 ^ '0.5' = 2 AS operator_root,
       pg_typeof(power(4::int128, 2::int128)), pg_typeof(4::int128 ^ 2::int128);
SELECT 9007199254740993::int128 <> 9007199254740992::bigint AS exact_bigint,
       9007199254740993::int128 < 9007199254740993.1 AS exact_numeric,
       9007199254740993.1 > 9007199254740993::int128 AS reverse_numeric;

-- Expected signs are independent of converting the integer to double.
WITH pairs(i,f,cmp) AS (VALUES
 ('-170141183460469231731687303715884105728'::int128,'-Infinity'::float8,1),
 ('-170141183460469231731687303715884105728','-170141183460469231731687303715884105728',0),
 ('-170141183460469231731687303715884105728','-2e38',1),
 ('170141183460469231731687303715884105727','170141183460469231731687303715884105728',-1),
 ('170141183460469231731687303715884105727','Infinity',-1),
 ('170141183460469231731687303715884105727','NaN',-1),
 ('-9007199254740993','-9007199254740992',-1),
 ('9007199254740993','9007199254740992',1),
 ('9007199254740992','9007199254740992',0),
 ('-1','-1.1',1), ('-1','-0.9',-1), ('0','-0',0),
 ('0','1e-300',-1), ('0','-1e-300',1), ('1','1.1',-1), ('1','0.9',1))
SELECT count(*) AS cases,
       bool_and(ARRAY[i=f,i<>f,i<f,i<=f,i>f,i>=f] =
                ARRAY[cmp=0,cmp<>0,cmp<0,cmp<=0,cmp>0,cmp>=0]) AS forward,
       bool_and(ARRAY[f=i,f<>i,f<i,f<=i,f>i,f>=i] =
                ARRAY[cmp=0,cmp<>0,cmp>0,cmp>=0,cmp<0,cmp<=0]) AS reverse
FROM pairs;
SELECT 16777217::int128 > 16777216::real, 16777216::real < 16777217::int128,
       1::int128 = ANY(ARRAY[0,1]::real[]), 1::int128 BETWEEN 0::real AND 1::float8,
       (1::int128 = NULL::float8) IS NULL, (NULL::real <> 1::int128) IS NULL;

-- Compare all six operators in both directions against exact quarter steps.
WITH pairs AS (
 SELECT a::int128 i, b::real/4::real f, a*4 x, b y
 FROM generate_series(-32,32) a CROSS JOIN generate_series(-129,129) b
)
SELECT count(*), bool_and(ARRAY[i=f,i<>f,i<f,i<=f,i>f,i>=f] =
                          ARRAY[x=y,x<>y,x<y,x<=y,x>y,x>=y]) AS forward,
       bool_and(ARRAY[f=i,f<>i,f<i,f<=i,f>i,f>=i] =
                ARRAY[y=x,y<>x,y<x,y<=x,y>x,y>=x]) AS reverse
FROM pairs;
