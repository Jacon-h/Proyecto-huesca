# bifi · Roles y privilegios, comentados (ASGBD RA3 · S8)

Qué roles hay, de quién es cada objeto y quién puede hacer qué en la base `bifi`. Todo sale de
`db/init/04_bifi.sh` (roles, dueños, vistas) y `db/privilegios.sql` (permisos); nada se ha hecho a mano.

> **Salidas reales: pendientes.** Lo que hay debajo de cada orden es la salida **esperada**, deducida de
> esos dos scripts. Hay que lanzar las órdenes en la VM (`docker compose exec -u postgres db psql -d bifi`)
> y pegar la salida real debajo, con la fecha. Si algo no coincide, se explica en «Diferencias».

## 1. `\du` · Roles

```
docker compose exec -u postgres db psql -d bifi -c '\du'
```

Salida esperada (el orden es alfabético; en PostgreSQL 16 la pertenencia a grupos se ve con `\drg`):

```
                                  List of roles
   Role name    |                         Attributes
----------------+------------------------------------------------------------
 administracion | Cannot login
 ana            | 2 connections                                    +
                | Password valid until 2027-06-30 00:00:00+02
 bifi_dueno     | Cannot login
 cesar          | 2 connections                                    +
                | Password valid until 2027-06-30 00:00:00+02
 investigadores | Cannot login
 jorge          | 2 connections                                    +
                | Password valid until 2027-06-30 00:00:00+02
 luis           | 2 connections                                    +
                | Password valid until 2027-06-30 00:00:00+02
 marta          | 2 connections                                    +
                | Password valid until 2027-06-30 00:00:00+02
 panel          | 10 connections                                   +
                | Password valid until infinity
 postgres       | Superuser, Create role, Create DB, Replication, Bypass RLS
 responsables   | Cannot login
 <DB_USER>      | 25 connections
```

Qué hay que ver:
- **`bifi_dueno` y los tres grupos: `Cannot login`.** Nadie entra con ellos: solo reúnen objetos
  (`bifi_dueno`) o permisos (los grupos).
- **Las cuentas personales caducan el 30/06/2027** (fin de curso) y tienen 2 conexiones como máximo.
  `panel` es un servicio: no caduca.
- **Solo `postgres` tiene atributos especiales**, y no entra por red (`pg_hba.conf`, línea 3). Ninguna otra
  cuenta puede crear bases ni roles.
- `resp_demo` (RA2) **no aparece**: `04_bifi.sh` lo ha borrado.

```
docker compose exec -u postgres db psql -d bifi -c '\drg'
```

```
 Role name |   Member of    | Options | Grantor
-----------+----------------+---------+----------
 ana       | investigadores | INHERIT, SET | postgres
 cesar     | administracion | INHERIT, SET | postgres
 jorge     | responsables   | INHERIT, SET | postgres
 luis      | investigadores | INHERIT, SET | postgres
 marta     | responsables   | INHERIT, SET | postgres
```

`INHERIT`: cada persona usa directamente los permisos de su grupo, sin tener que hacer `SET ROLE`.

Salida real: *pendiente*

## 2. `\dn+` y `\dp negocio.*` · Dueños y permisos de objetos

```
docker compose exec -u postgres db psql -d bifi -c '\dn+'
```

```
  Name   |   Owner    |      Access privileges       | Description
---------+------------+------------------------------+-------------
 negocio | bifi_dueno | bifi_dueno=UC/bifi_dueno    +|
         |            | panel=U/bifi_dueno          +|
         |            | investigadores=U/bifi_dueno +|
         |            | responsables=U/bifi_dueno   +|
         |            | administracion=U/bifi_dueno  |
 panel   | panel      | panel=UC/panel               |
 public  | pg_database_owner | pg_database_owner=UC/pg_database_owner |
```

- `U` = `USAGE` (puede nombrar lo que hay dentro), `C` = `CREATE` (puede crear objetos). En `negocio`, `C`
  solo lo tiene `bifi_dueno`. En `panel`, solo `panel`.
- En ninguna fila aparece `=U` o `=UC` sin nombre delante: eso sería `PUBLIC`, y no tiene nada.

```
docker compose exec -u postgres db psql -d bifi -c '\dp negocio.*'
```

```
 Schema  |       Name       | Type  |          Access privileges           |        Column privileges
---------+------------------+-------+--------------------------------------+---------------------------------
 negocio | consumo          | view  | bifi_dueno=arwdDxt/bifi_dueno       +|
         |                  |       | panel=r/bifi_dueno                  +|
         |                  |       | administracion=r/bifi_dueno          |
 negocio | factura          | view  | bifi_dueno=arwdDxt/bifi_dueno       +|
         |                  |       | responsables=r/bifi_dueno            |
 negocio | factura_proyecto | view  | bifi_dueno=arwdDxt/bifi_dueno       +|
         |                  |       | panel=r/bifi_dueno                  +|
         |                  |       | administracion=r/bifi_dueno          |
 negocio | mi_consumo       | view  | bifi_dueno=arwdDxt/bifi_dueno       +|
         |                  |       | investigadores=r/bifi_dueno          |
 negocio | miembros         | table | bifi_dueno=arwdDxt/bifi_dueno       +|
         |                  |       | panel=ard/bifi_dueno                +|
         |                  |       | administracion=ar/bifi_dueno         |
 negocio | proyectos        | table | bifi_dueno=arwdDxt/bifi_dueno       +|
         |                  |       | panel=ar/bifi_dueno                 +|
         |                  |       | administracion=ar/bifi_dueno         |
 negocio | uso              | view  | bifi_dueno=arwdDxt/bifi_dueno       +|
         |                  |       | administracion=r/bifi_dueno          |
 negocio | usos             | table | bifi_dueno=arwdDxt/bifi_dueno       +|
         |                  |       | panel=r/bifi_dueno                  +|
         |                  |       | administracion=r/bifi_dueno          |
 negocio | usos_id_seq      | sequence | (vacío: nadie inserta en usos desde fuera)  |
 negocio | usuarios         | table | bifi_dueno=arwdDxt/bifi_dueno       +| usuario:                       +
         |                  |       | panel=r/bifi_dueno                   |   administracion=r/bifi_dueno  +
         |                  |       |                                      | nombre:                        +
         |                  |       |                                      |   administracion=r/bifi_dueno  +
         |                  |       |                                      | perfil:                        +
         |                  |       |                                      |   administracion=r/bifi_dueno
```

Cómo se lee `rol=letras/quien_lo_dio`: `r` = `SELECT`, `a` = `INSERT`, `w` = `UPDATE`, `d` = `DELETE`,
`D` = `TRUNCATE`, `x` = `REFERENCES`, `t` = `TRIGGER`.

- **Todo es de `bifi_dueno`** (`arwdDxt/bifi_dueno`). Como no puede entrar, nadie puede borrar ni cambiar
  la estructura de las tablas desde una conexión normal (`must be owner of table`).
- **Ninguna fila tiene a una persona** (`ana=`, `marta=`…): todo va a grupos y a `panel` (S3).
- **Nadie tiene `w` (`UPDATE`).** `d` (`DELETE`) solo lo tiene `panel`, y solo en `miembros`.
- **`usos` solo se lee** (`panel=r`, `administracion=r`): el consumo no se puede inventar ni borrar desde
  el panel ni desde una cuenta personal.
- **`investigadores` y `responsables` solo tienen su vista** (`mi_consumo`, `factura`). No pueden leer las
  tablas que hay detrás: la vista las lee con los permisos de `bifi_dueno` y les devuelve sus filas.
- **`usuarios`: `administracion` no tiene permiso en la tabla, sino por columnas** (`usuario`, `nombre`,
  `perfil`): no puede leer `hash`.

Salida real: *pendiente*

## 3. Tabla cruzada con `has_table_privilege`

Para cada rol y cada objeto de `negocio`: `S` = `SELECT`, `I` = `INSERT`, `U` = `UPDATE`, `D` = `DELETE`.
`has_table_privilege` cuenta también lo que llega por un grupo, así que `ana`, `marta` y `cesar` deben salir
igual que su grupo, aunque ninguno tenga permisos propios.

```sql
docker compose exec -u postgres db psql -d bifi <<'SQL'
WITH r(rol) AS (VALUES ('panel'), ('investigadores'), ('ana'), ('responsables'), ('marta'),
                       ('administracion'), ('cesar'), ('bifi_dueno')),
     o(obj) AS (VALUES ('usuarios'), ('proyectos'), ('miembros'), ('usos'), ('uso'),
                       ('consumo'), ('factura_proyecto'), ('mi_consumo'), ('factura')),
     p AS (SELECT rol, obj,
                  coalesce(nullif(concat(
                      CASE WHEN has_table_privilege(rol, 'negocio.' || obj, 'SELECT') THEN 'S' END,
                      CASE WHEN has_table_privilege(rol, 'negocio.' || obj, 'INSERT') THEN 'I' END,
                      CASE WHEN has_table_privilege(rol, 'negocio.' || obj, 'UPDATE') THEN 'U' END,
                      CASE WHEN has_table_privilege(rol, 'negocio.' || obj, 'DELETE') THEN 'D' END), ''), '-') AS priv
           FROM r, o)
SELECT rol,
       max(priv) FILTER (WHERE obj = 'usuarios')         AS usuarios,
       max(priv) FILTER (WHERE obj = 'proyectos')        AS proyectos,
       max(priv) FILTER (WHERE obj = 'miembros')         AS miembros,
       max(priv) FILTER (WHERE obj = 'usos')             AS usos,
       max(priv) FILTER (WHERE obj = 'uso')              AS uso,
       max(priv) FILTER (WHERE obj = 'consumo')          AS consumo,
       max(priv) FILTER (WHERE obj = 'factura_proyecto') AS factura_proyecto,
       max(priv) FILTER (WHERE obj = 'mi_consumo')       AS mi_consumo,
       max(priv) FILTER (WHERE obj = 'factura')          AS factura
FROM p GROUP BY rol ORDER BY min(array_position(ARRAY['panel','investigadores','ana','responsables','marta','administracion','cesar','bifi_dueno'], rol));
SQL
```

Salida esperada:

| rol | usuarios | proyectos | miembros | usos | uso | consumo | factura_proyecto | mi_consumo | factura |
|---|---|---|---|---|---|---|---|---|---|
| `panel` | S | SI | SID | S | - | S | S | - | - |
| `investigadores` | - | - | - | - | - | - | - | S | - |
| `ana` | - | - | - | - | - | - | - | S | - |
| `responsables` | - | - | - | - | - | - | - | - | S |
| `marta` | - | - | - | - | - | - | - | - | S |
| `administracion` | - (\*) | SI | SI | S | S | S | S | - | - |
| `cesar` | - (\*) | SI | SI | S | S | S | S | - | - |
| `bifi_dueno` | SIUD | SIUD | SIUD | SIUD | SIUD | SIUD | SIUD | SIUD | SIUD |

(\*) `has_table_privilege` mira el permiso sobre **la tabla entera**. `administracion` solo lo tiene sobre
tres columnas, así que sale `-`. Se comprueba aparte:

```sql
SELECT c, has_column_privilege('cesar', 'negocio.usuarios', c, 'SELECT')
FROM unnest(ARRAY['usuario', 'nombre', 'perfil', 'hash']) AS c;
--  usuario | t
--  nombre  | t
--  perfil  | t
--  hash    | f
```

Lo que demuestra la tabla:
- **Mínimo privilegio por perfil.** Cada grupo tiene una sola cosa (las vistas personales) o lo justo para su
  trabajo (`administracion`, `panel`). Nadie, salvo el dueño, tiene `U`.
- **Las personas heredan, no tienen nada propio.** `ana` = `investigadores`, `marta` = `responsables`,
  `cesar` = `administracion`. Si `marta` cambia de grupo, basta con `REVOKE`/`GRANT` de pertenencia.
- **`bifi_dueno` lo tiene todo porque es el dueño**, pero no puede entrar.

Salida real: *pendiente*

## 4. Base y esquemas

```sql
docker compose exec -u postgres db psql -d bifi -c "
SELECT rol,
       has_database_privilege(rol, 'bifi', 'CONNECT')   AS connect_bifi,
       has_database_privilege(rol, 'bifi', 'TEMPORARY') AS temp_bifi,
       has_schema_privilege(rol, 'negocio', 'USAGE')    AS usage_negocio,
       has_schema_privilege(rol, 'negocio', 'CREATE')   AS create_negocio,
       has_schema_privilege(rol, 'public', 'CREATE')    AS create_public,
       has_schema_privilege(rol, 'panel', 'CREATE')     AS create_panel
FROM unnest(ARRAY['panel', 'ana', 'marta', 'cesar', 'bifi_dueno']) AS rol"
```

| rol | connect_bifi | temp_bifi | usage_negocio | create_negocio | create_public | create_panel |
|---|---|---|---|---|---|---|
| `panel` | t | f | t | **f** | f | **t** |
| `ana` | t | f | t | f | f | f |
| `marta` | t | f | t | f | f | f |
| `cesar` | t | f | t | f | f | f |
| `bifi_dueno` | f | f | t | t | f | f |

- `CREATE` en `negocio`: solo `bifi_dueno`. `panel` crea solo en su esquema (S4).
- `TEMPORARY` (crear tablas temporales): nadie. Venía de `PUBLIC` y se ha quitado (S5).
- `bifi_dueno` no tiene `CONNECT`: aunque pudiera iniciar sesión, no podría abrir la base.

Salida real: *pendiente*

## Diferencias

*Pendiente: anotar aquí cualquier diferencia entre la salida esperada y la real, y por qué.*
