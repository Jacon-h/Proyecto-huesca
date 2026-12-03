#!/bin/bash
# db/init/04_bifi.sh · Base bifi: roles, esquemas, tablas y vistas (ASGBD RA2 y RA3)
#
# Cuándo se ejecuta:
#   1. PostgreSQL lo lanza solo al crear el volumen por primera vez (después de 01, 02 y 03).
#   2. instalar.sh lo repite en cada instalación:
#        docker exec -u postgres mi-postgres bash /docker-entrypoint-initdb.d/04_bifi.sh
# Por eso está escrito para poder repetirse sin error (idempotente): crea lo que falta y vuelve a fijar
# contraseñas, caducidades, límites, dueños y permisos (si cambias una contraseña en .env, se aplica al repetir).
#
# Qué hace, por partes:
#   0. Recrea bifi con ICU si venía de una versión con colación libc y está vacía.
#   1. La base y los roles: bifi_dueno, los grupos, panel y las cuentas personales.
#   2. La base de la web (DB_NAME): solo entra su usuario.
#   3. Quita resp_demo (el usuario de pruebas de RA2), que ya no hace falta.
#   4. Esquemas, tablas y vistas de bifi, todo propiedad de bifi_dueno (menos el esquema panel).
#   5. Los privilegios: db/privilegios.sql (compose.yaml lo monta en /etc/postgresql/privilegios.sql).
#
# Contraseñas por variables de entorno desde .env (compose.yaml). Aquí no hay ninguna:
#   BIFI_DB, BIFI_PANEL_USER, BIFI_PANEL_PASSWORD     la base y la aplicación del panel
#   BIFI_<PERSONA>_PASSWORD                           una por cuenta personal (ana, luis, marta, jorge, cesar)
# Los nombres de las cuentas personales y de los grupos son fijos: son los usuarios del panel
# (panel/datos-ejemplo/usuarios.json) y las vistas los comparan con current_user.
set -e

FIN_CURSO='2027-06-30'                      # las cuentas personales caducan a fin de curso (S2)
PRIVILEGIOS=/etc/postgresql/privilegios.sql # db/privilegios.sql, montado por compose.yaml

for v in BIFI_DB BIFI_PANEL_USER BIFI_PANEL_PASSWORD DB_USER \
         BIFI_ANA_PASSWORD BIFI_LUIS_PASSWORD BIFI_MARTA_PASSWORD BIFI_JORGE_PASSWORD BIFI_CESAR_PASSWORD; do
    if [ -z "${!v}" ]; then
        echo "04_bifi.sh: falta $v (en .env)" >&2
        exit 1
    fi
done
if [ "$POSTGRES_DB" = "$BIFI_DB" ]; then
    echo "04_bifi.sh: DB_NAME y BIFI_DB no pueden ser iguales: $BIFI_DB se crea aparte con colación española." >&2
    exit 1
fi
if [ ! -r "$PRIVILEGIOS" ]; then
    echo "04_bifi.sh: no encuentro $PRIVILEGIOS (db/privilegios.sql; mira los volumes del servicio db en compose.yaml)" >&2
    exit 1
fi

# En el SQL de abajo:  :'variable' = valor entre comillas (texto)   :"variable" = nombre (base o usuario)

# ------------------------------------------------------------------ 0. bifi creada antes con colación libc
# Las versiones anteriores creaban la base con colación libc (es_ES.UTF-8). Ahora es ICU (es-ES), y la
# colación de una base no se puede cambiar después de crearla: hay que volver a crearla.
# Solo se hace si la base está VACÍA. Si tiene tablas (las del panel, por ejemplo), se avisa y no se toca
# nada: habría que hacer copia, borrarla a mano y repetir este script.
proveedor=$(psql -qtAX -v ON_ERROR_STOP=1 --username "$POSTGRES_USER" --dbname postgres -v base="$BIFI_DB" <<'SQL'
SELECT datlocprovider FROM pg_database WHERE datname = :'base';
SQL
)
if [ "$proveedor" = c ]; then      # c = libc, i = icu
    objetos=$(psql -qtAX -v ON_ERROR_STOP=1 --username "$POSTGRES_USER" --dbname "$BIFI_DB" <<'SQL'
SELECT count(*) FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace
WHERE c.relkind IN ('r', 'p', 'v', 'm', 'S')
  AND n.nspname NOT IN ('pg_catalog', 'information_schema') AND n.nspname NOT LIKE 'pg_toast%';
SQL
)
    if [ "$objetos" = 0 ]; then
        echo "04_bifi.sh: $BIFI_DB estaba con colación libc y vacía: se vuelve a crear con ICU (es-ES)"
        psql -v ON_ERROR_STOP=1 --username "$POSTGRES_USER" --dbname postgres -v base="$BIFI_DB" <<'SQL'
SELECT format('DROP DATABASE %I WITH (FORCE)', :'base') \gexec
SQL
    else
        echo "04_bifi.sh: AVISO: $BIFI_DB usa colación libc y tiene $objetos objetos: no se recrea (db/README.md, P7)" >&2
    fi
fi

# ------------------------------------------------------------------ 1. Base y roles
psql -v ON_ERROR_STOP=1 --username "$POSTGRES_USER" --dbname postgres \
     -v base="$BIFI_DB" -v fin_curso="$FIN_CURSO" \
     -v usuario_panel="$BIFI_PANEL_USER" -v clave_panel="$BIFI_PANEL_PASSWORD" \
     -v clave_ana="$BIFI_ANA_PASSWORD"     -v clave_luis="$BIFI_LUIS_PASSWORD" \
     -v clave_marta="$BIFI_MARTA_PASSWORD" -v clave_jorge="$BIFI_JORGE_PASSWORD" \
     -v clave_cesar="$BIFI_CESAR_PASSWORD" <<'SQL'

-- P7 · La base en UTF-8 con colación ICU española (es-ES).
-- LOCALE_PROVIDER icu: la ordenación la hace la librería ICU (igual en cualquier sistema operativo),
-- no la libc del contenedor. LC_COLLATE/LC_CTYPE siguen siendo obligatorios para lo que no hace ICU
-- (mensajes, clasificación de caracteres); es_ES.UTF-8 lo genera db/Dockerfile.
-- Se parte de template0 porque template1 ya tiene otra colación y no se podría cambiar.
-- CREATE DATABASE no admite "IF NOT EXISTS": el SELECT solo produce la orden si la base no existe,
-- y \gexec la ejecuta. format('%I') pone el nombre como identificador de SQL.
SELECT format('CREATE DATABASE %I
                   TEMPLATE        template0
                   ENCODING        ''UTF8''
                   LOCALE_PROVIDER icu
                   ICU_LOCALE      ''es-ES''
                   LC_COLLATE      ''es_ES.UTF-8''
                   LC_CTYPE        ''es_ES.UTF-8''', :'base')
WHERE NOT EXISTS (SELECT 1 FROM pg_database WHERE datname = :'base') \gexec

-- P7 · Zona horaria de la propia base (además de timezone en postgresql.conf, que vale para todo el servidor).
ALTER DATABASE :"base" SET timezone = 'Europe/Madrid';

-- S1, S3 · Roles sin login: el dueño de los datos y los tres grupos. Nadie entra con ellos; solo reúnen
-- objetos (bifi_dueno) o permisos (los grupos). Se crean si no existen.
SELECT format('CREATE ROLE %I NOLOGIN', r)
FROM unnest(ARRAY['bifi_dueno', 'investigadores', 'responsables', 'administracion']) AS r
WHERE NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = r) \gexec
SELECT format('ALTER ROLE %I WITH NOLOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION NOBYPASSRLS', r)
FROM unnest(ARRAY['bifi_dueno', 'investigadores', 'responsables', 'administracion']) AS r \gexec

-- La aplicación del panel (entra desde Compose, P1). No caduca: es un servicio, no una persona.
SELECT format('CREATE ROLE %I LOGIN', :'usuario_panel')
WHERE NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = :'usuario_panel') \gexec
ALTER ROLE :"usuario_panel" WITH LOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION NOBYPASSRLS
                            CONNECTION LIMIT 10 PASSWORD :'clave_panel' VALID UNTIL 'infinity';

-- S2 · Cuentas personales: con login, su contraseña de .env y caducidad a fin de curso. INHERIT (el
-- valor por defecto): usan directamente los permisos de su grupo, sin SET ROLE.
SELECT format('CREATE ROLE %I LOGIN', u)
FROM unnest(ARRAY['ana', 'luis', 'marta', 'jorge', 'cesar']) AS u
WHERE NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = u) \gexec

ALTER ROLE ana   WITH LOGIN INHERIT NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION NOBYPASSRLS CONNECTION LIMIT 2
                 PASSWORD :'clave_ana'   VALID UNTIL :'fin_curso';
ALTER ROLE luis  WITH LOGIN INHERIT NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION NOBYPASSRLS CONNECTION LIMIT 2
                 PASSWORD :'clave_luis'  VALID UNTIL :'fin_curso';
ALTER ROLE marta WITH LOGIN INHERIT NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION NOBYPASSRLS CONNECTION LIMIT 2
                 PASSWORD :'clave_marta' VALID UNTIL :'fin_curso';
ALTER ROLE jorge WITH LOGIN INHERIT NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION NOBYPASSRLS CONNECTION LIMIT 2
                 PASSWORD :'clave_jorge' VALID UNTIL :'fin_curso';
ALTER ROLE cesar WITH LOGIN INHERIT NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION NOBYPASSRLS CONNECTION LIMIT 2
                 PASSWORD :'clave_cesar' VALID UNTIL :'fin_curso';

-- S3 · Cada persona en su grupo (el perfil que tiene en el panel). Los permisos se dan a los grupos.
GRANT investigadores TO ana, luis;
GRANT responsables   TO marta, jorge;
GRANT administracion TO cesar;

-- P6 · Ninguna consulta puede durar más de 5 s, ni una transacción quedarse abierta y parada (con filas
-- bloqueadas) más de lo indicado. Por usuario y no en postgresql.conf para no cortar al administrador.
-- Estos SET NO se heredan del grupo: se fijan en cada cuenta que entra.
ALTER ROLE :"usuario_panel" SET statement_timeout = '5s';
ALTER ROLE :"usuario_panel" SET idle_in_transaction_session_timeout = '15s';
SELECT format('ALTER ROLE %I SET statement_timeout = %L', u, '5s'),
       format('ALTER ROLE %I SET idle_in_transaction_session_timeout = %L', u, '60s'),
       -- S7 · Las personas escriben "mi_consumo" o "factura" sin "negocio.": el esquema va en su search_path.
       format('ALTER ROLE %I SET search_path = negocio, public', u)
FROM unnest(ARRAY['ana', 'luis', 'marta', 'jorge', 'cesar']) AS u \gexec
SQL

# ------------------------------------------------------------------ 2. La base de la web (DB_NAME)
# A la base de la web solo entra su usuario (DB_USER). Ni el panel ni nadie de bifi.
psql -v ON_ERROR_STOP=1 --username "$POSTGRES_USER" --dbname "$POSTGRES_DB" \
     -v base_web="$POSTGRES_DB" -v usuario_web="$DB_USER" -v usuario_panel="$BIFI_PANEL_USER" <<'SQL'
REVOKE ALL     ON DATABASE :"base_web" FROM PUBLIC;
REVOKE ALL     ON DATABASE :"base_web" FROM :"usuario_panel", investigadores, responsables, administracion;
GRANT  CONNECT ON DATABASE :"base_web" TO :"usuario_web";

-- P5 · La web abre una conexión por petición: con un límite propio no puede agotar max_connections
-- (postgresql.conf) y dejar sin sitio al panel ni a las personas.
ALTER ROLE :"usuario_web" CONNECTION LIMIT 25;
SQL

# ------------------------------------------------------------------ 3. Fuera resp_demo (S2)
# resp_demo era el usuario de pruebas de RA2. Lo sustituyen las cuentas personales. Para poder borrar un
# rol no puede quedarle nada: REASSIGN OWNED pasa lo que tenga a otro dueño y DROP OWNED quita sus
# permisos. Las dos órdenes valen solo para la base en la que se lanzan (y para los objetos compartidos,
# como el CONNECT de una base): por eso se repiten en bifi y en la base de la web. Si ya no existe, nada.
for base in "$BIFI_DB" "$POSTGRES_DB"; do
    psql -v ON_ERROR_STOP=1 --username "$POSTGRES_USER" --dbname "$base" <<'SQL'
SELECT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'resp_demo') AS hay_resp_demo \gset
\if :hay_resp_demo
REASSIGN OWNED BY resp_demo TO CURRENT_USER;
DROP OWNED BY resp_demo;
\endif
SQL
done
psql -v ON_ERROR_STOP=1 --username "$POSTGRES_USER" --dbname postgres <<'SQL'
SELECT pg_terminate_backend(pid) FROM pg_stat_activity WHERE usename = 'resp_demo';
DROP ROLE IF EXISTS resp_demo;
SQL

# ------------------------------------------------------------------ 4. Esquemas, tablas y vistas (S1, S6, S7)
# negocio  Los datos y las vistas. Su dueño, y el de todo lo que hay dentro, es bifi_dueno (NOLOGIN): nadie
#          puede entrar con él, así que nadie puede borrar ni cambiar las tablas desde una conexión normal.
#          Ni siquiera el panel: solo trabaja con filas (db/privilegios.sql).
# panel    Lo propio de la aplicación (la auditoría panel.acceso). Su dueño es el usuario del panel, que crea
#          ahí lo que necesita (CREATE TABLE IF NOT EXISTS desde panel/comun/sesion.php).
#
# CREATE ... IF NOT EXISTS porque este script se repite en cada instalación. Si se cambia la definición
# de una tabla que ya existe, aquí no se aplica: hay que hacer el ALTER TABLE a mano.
psql -v ON_ERROR_STOP=1 --username "$POSTGRES_USER" --dbname "$BIFI_DB" \
     -v usuario_panel="$BIFI_PANEL_USER" <<'SQL'
BEGIN;

CREATE SCHEMA IF NOT EXISTS negocio AUTHORIZATION bifi_dueno;
ALTER SCHEMA negocio OWNER TO bifi_dueno;

-- Las versiones anteriores tenían las tablas en public. Se mueven a negocio con sus datos, índices y
-- claves (SET SCHEMA no copia nada: cambia la tabla de sitio). Solo si todavía no se ha hecho.
DO $$
DECLARE
    t text;
BEGIN
    FOREACH t IN ARRAY ARRAY['usuarios', 'proyectos', 'miembros', 'usos'] LOOP
        IF to_regclass('public.' || t) IS NOT NULL AND to_regclass('negocio.' || t) IS NULL THEN
            EXECUTE format('ALTER TABLE public.%I SET SCHEMA negocio', t);
        END IF;
    END LOOP;
END $$;

-- Lo que ya existía (creado por postgres en versiones anteriores) pasa a bifi_dueno. Con las tablas
-- cambian también sus secuencias e índices.
DO $$
DECLARE
    o record;
BEGIN
    FOR o IN SELECT c.relname, c.relkind
             FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace
             WHERE n.nspname = 'negocio' AND c.relkind IN ('r', 'p', 'v', 'm')
               AND pg_get_userbyid(c.relowner) <> 'bifi_dueno'
    LOOP
        EXECUTE format(CASE o.relkind WHEN 'v' THEN 'ALTER VIEW negocio.%I OWNER TO bifi_dueno'
                                      WHEN 'm' THEN 'ALTER MATERIALIZED VIEW negocio.%I OWNER TO bifi_dueno'
                                      ELSE          'ALTER TABLE negocio.%I OWNER TO bifi_dueno' END, o.relname);
    END LOOP;
END $$;

-- Lo que se cree desde aquí nace ya con bifi_dueno como dueño.
SET ROLE bifi_dueno;

CREATE TABLE IF NOT EXISTS negocio.usuarios (
    usuario varchar(32)  PRIMARY KEY CHECK (usuario ~ '^[a-z][a-z0-9_]*$'),
    nombre  varchar(100) NOT NULL,
    perfil  varchar(20)  NOT NULL CHECK (perfil IN ('investigador', 'responsable', 'cesar')),
    hash    varchar(255) NOT NULL          -- password_hash() de PHP; nunca la contraseña
);

CREATE TABLE IF NOT EXISTS negocio.proyectos (
    codigo      varchar(8)   PRIMARY KEY CHECK (codigo ~ '^[A-Z]{3}-[0-9]{4}$'),
    titulo      varchar(120) NOT NULL CHECK (char_length(titulo) >= 5),
    responsable varchar(32)  NOT NULL REFERENCES negocio.usuarios,
    tarifa      varchar(20)  NOT NULL CHECK (tarifa IN ('academica', 'empresa'))
);

CREATE TABLE IF NOT EXISTS negocio.miembros (
    proyecto varchar(8)  REFERENCES negocio.proyectos,
    usuario  varchar(32) REFERENCES negocio.usuarios,
    PRIMARY KEY (proyecto, usuario)
);

CREATE TABLE IF NOT EXISTS negocio.usos (
    id       integer      GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    proyecto varchar(8)   NOT NULL REFERENCES negocio.proyectos,
    usuario  varchar(32)  NOT NULL REFERENCES negocio.usuarios,
    maquina  varchar(50)  NOT NULL,
    nucleos  integer      NOT NULL CHECK (nucleos > 0),
    horas    numeric(8,2) NOT NULL CHECK (horas > 0),
    fecha    date         NOT NULL
);
CREATE INDEX IF NOT EXISTS usos_proyecto ON negocio.usos (proyecto);

-- S6 · Consumo de cada persona en cada proyecto, con su importe. Precio por núcleo-hora según la tarifa
-- del proyecto (valores de ejemplo, no las tarifas reales del CESAR). Sin filtrar por persona: la usa el
-- panel, que aplica él mismo quién ve qué. El importe se redondea por persona y la factura suma esas líneas.
CREATE OR REPLACE VIEW negocio.consumo AS
SELECT u.proyecto,
       u.usuario,
       sum(u.nucleos * u.horas) AS nucleo_horas,
       round(sum(u.nucleos * u.horas)
             * CASE p.tarifa WHEN 'empresa' THEN 0.035 ELSE 0.010 END, 2) AS importe
FROM negocio.usos u
JOIN negocio.proyectos p ON p.codigo = u.proyecto
GROUP BY u.proyecto, u.usuario, p.tarifa;

-- S6 · Factura estimada de cada proyecto (también de los que aún no tienen consumo: 0). Sin filtrar.
CREATE OR REPLACE VIEW negocio.factura_proyecto AS
SELECT p.codigo                         AS proyecto,
       p.responsable,
       coalesce(sum(c.nucleo_horas), 0) AS nucleo_horas,
       coalesce(sum(c.importe), 0)      AS importe
FROM negocio.proyectos p
LEFT JOIN negocio.consumo c ON c.proyecto = p.codigo
GROUP BY p.codigo, p.responsable;

-- S6 · Lo de cada persona, filtrado por quien consulta. current_user, dentro de una vista, es el usuario
-- que hace la consulta (no el dueño de la vista): ana solo recibe las filas de ana. La vista lee las tablas
-- con los permisos de su dueño (bifi_dueno), así que la persona no necesita, ni tiene, SELECT en ellas.
-- security_barrier: el WHERE se aplica antes que cualquier condición que añada quien consulta, para que una
-- función suya no pueda ver filas ajenas antes del filtro.
CREATE OR REPLACE VIEW negocio.mi_consumo WITH (security_barrier) AS
SELECT proyecto, usuario, nucleo_horas, importe
FROM negocio.consumo
WHERE usuario = current_user::text;

CREATE OR REPLACE VIEW negocio.factura WITH (security_barrier) AS
SELECT proyecto, responsable, nucleo_horas, importe
FROM negocio.factura_proyecto
WHERE responsable = current_user::text;

-- S7 · Sinónimo. PostgreSQL no tiene CREATE SYNONYM: una vista que devuelve la tabla tal cual hace lo
-- mismo. El enunciado y el modelo de datos de clase llaman "uso" a la tabla de consumos; aquí se llama
-- "usos" desde antes (la usan el panel y los scripts de carga). negocio.uso deja usar el nombre del
-- enunciado sin renombrar la tabla ni romper el panel. Es una vista simple: también admite INSERT, UPDATE
-- y DELETE, pero solo a quien tenga ese privilegio sobre la propia vista (nadie: db/privilegios.sql).
CREATE OR REPLACE VIEW negocio.uso AS
SELECT id, proyecto, usuario, maquina, nucleos, horas, fecha
FROM negocio.usos;

RESET ROLE;

-- R4 · Esquema propio del panel: su dueño es el usuario del panel, que crea ahí sus tablas.
CREATE SCHEMA IF NOT EXISTS panel AUTHORIZATION :"usuario_panel";
ALTER SCHEMA panel OWNER TO :"usuario_panel";

COMMIT;
SQL

# ------------------------------------------------------------------ 5. Privilegios (S3, S4, S5)
psql -v ON_ERROR_STOP=1 --username "$POSTGRES_USER" --dbname "$BIFI_DB" \
     -v base="$BIFI_DB" -v usuario_panel="$BIFI_PANEL_USER" -f "$PRIVILEGIOS"

echo "04_bifi.sh: base $BIFI_DB, roles (bifi_dueno, grupos, $BIFI_PANEL_USER, cuentas personales), esquemas y privilegios listos"
