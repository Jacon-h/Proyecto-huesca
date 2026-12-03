#!/bin/bash
# db/pruebas/probar.sh · Pruebas de ASGBD RA2 lanzadas desde el servidor
#
#   sudo ./db/pruebas/probar.sh            P1, P2, P4–P8, RA3 Q1–Q12, pg_hba_file_rules, puerto publicado,
#                                          .pgpass 644/600 y qué IP ve el gestor (no para nada)
#   sudo ./db/pruebas/probar.sh parada     además, la prueba de stop_grace_period (para y arranca la base)
#
# P3 (el responsable desde OTRO equipo del aula) se hace a mano: db/README.md, apartado "Pruebas".
# instalar.sh verificar lo lanza sin "parada". Devuelve 0 si todo va bien y 1 si algo falla.
# Las contraseñas se leen de .env y viajan por variables de entorno: no aparecen en pantalla.

cd "$(dirname "$0")/../.." || exit 1
[ "$(id -u)" -eq 0 ] || { echo "ERROR: ejecútalo con sudo:  sudo ./db/pruebas/probar.sh"; exit 1; }
[ -f .env ] || { echo "ERROR: no hay .env"; exit 1; }
set -a; source .env; set +a
source sede.env
command -v psql >/dev/null || { echo "ERROR: falta psql en el servidor (sudo ./instalar.sh web lo instala)"; exit 1; }

IP_SERVIDOR="${IP_AULA%/*}"            # la IP del servidor en el aula (sede.env)
USUARIO_SO="${SUDO_USER:-root}"        # quien ha lanzado sudo: es quien tiene ~/.pgpass
FALLOS=0

titulo() { echo; echo "== $*"; }
bien()   { echo "OK    $*"; }
mal()    { echo "FALLO $*"; FALLOS=1; }

# --- Formas de conectarse --------------------------------------------------------------------

# Administrador por socket dentro del contenedor (línea 1 de pg_hba.conf: peer)
admin_sql() {                    # admin_sql <base> <sql>
    docker exec -u postgres mi-postgres psql -d "$1" -tAc "$2" 2>&1
}

# Cliente psql del propio servidor, por red
servidor_sql() {                 # servidor_sql <ip> <usuario> <clave> <sql>
    PGPASSWORD="$3" PGCONNECT_TIMEOUT=5 psql -h "$1" -U "$2" -d bifi -tAc "$4" 2>&1
}

# ¿La respuesta es un rechazo de pg_hba.conf?
rechazado() { grep -q "pg_hba.conf rejects connection"; }

# --- P7 · bifi en UTF-8 con colación española --------------------------------------------------
titulo "P7 · Base bifi"
r=$(admin_sql postgres "SELECT pg_encoding_to_char(encoding) || ' ' || datlocprovider || ' ' || coalesce(daticulocale, '-')
                        FROM pg_database WHERE datname = 'bifi'")
if [ "$r" = "UTF8 i es-ES" ]; then bien "bifi: UTF8, colación ICU es-ES ($r)"; else mal "bifi: esperaba 'UTF8 i es-ES' (i = icu) y salió '$r'"; fi

r=$(admin_sql bifi "SHOW timezone")
if [ "$r" = Europe/Madrid ]; then bien "zona horaria en bifi: $r"; else mal "zona horaria en bifi: $r"; fi

# Sin entrada "=…" en datacl: PUBLIC no tiene nada (ni CONNECT ni TEMP ni CREATE: el "=Tc" por defecto, quitado)
r=$(admin_sql postgres "SELECT datacl FROM pg_database WHERE datname = 'bifi'")
if [ -n "$r" ] && ! echo "$r" | grep -qE '[{,]='; then bien "PUBLIC sin privilegios en bifi: $r"; else mal "privilegios de bifi: '$r'"; fi

r=$(admin_sql bifi "SELECT string_agg(palabra, ' ' ORDER BY palabra)
                    FROM (VALUES ('oso'), ('ñu'), ('nube'), ('Ávila'), ('zorro')) AS t(palabra)")
if [ "$r" = "Ávila nube ñu oso zorro" ]; then bien "orden español: $r"; else mal "orden: salió '$r' (con colación C sería 'nube oso zorro Ávila ñu')"; fi

# --- P1 · El panel entra desde Compose ---------------------------------------------------------
titulo "P1 · El panel entra en bifi desde Compose"
r=$(docker exec panel php /var/www/panel/pruebas/estado-bifi.php 2>&1)
echo "$r" | sed 's/^/      /'
if echo "$r" | grep -q "^usuario: panel$"; then bien "el panel entra como 'panel'"; else mal "el panel no entra en bifi"; fi
IP_DESDE_COMPOSE=$(echo "$r" | awk -F': ' '$1 == "IP que ve el gestor" {print $2}')

# --- Aislamiento · La base del panel es SOLO del panel ----------------------------------------
# bifi (BIFI_DB) es la base del panel; DB_NAME es la de la web. Ninguno de los dos usuarios
# de aplicación puede abrir la base del otro (los permisos CONNECT los pone db/init/04_bifi.sh).
titulo "Aislamiento · cada aplicación con su base"
if [ "$BIFI_DB" != "$DB_NAME" ]; then bien "base del panel ($BIFI_DB) distinta de la de la web ($DB_NAME)"; else mal "BIFI_DB y DB_NAME son la misma base"; fi
r=$(docker exec -e PGPASSWORD="$BIFI_PANEL_PASSWORD" mi-postgres psql -h db -U "$BIFI_PANEL_USER" -d "$DB_NAME" -tAc 'SELECT 1' 2>&1)
if echo "$r" | grep -q "permission denied for database"; then bien "$BIFI_PANEL_USER no puede abrir la base de la web ($DB_NAME)"; else mal "$BIFI_PANEL_USER en $DB_NAME: $r"; fi
r=$(docker exec -e PGPASSWORD="$DB_PASSWORD" mi-postgres psql -h db -U "$DB_USER" -d "$BIFI_DB" -tAc 'SELECT 1' 2>&1)
if echo "$r" | grep -q "permission denied for database"; then bien "$DB_USER (web) no puede abrir la base del panel ($BIFI_DB)"; else mal "$DB_USER en $BIFI_DB: $r"; fi

# --- Tablas del panel · Mínimo privilegio -----------------------------------------------------
# El panel solo tiene lo que usa cada página (db/init/04_bifi.sh, apartado 3). Las órdenes prohibidas llevan
# WHERE false: PostgreSQL comprueba los permisos antes de ejecutar, así que se ve el rechazo sin tocar
# ninguna fila aunque alguna se colara.
titulo "Tablas del panel · el usuario $BIFI_PANEL_USER solo tiene lo que usa"
panel_sql() {                    # panel_sql <sql>  (desde Compose, como el panel de verdad)
    docker exec -e PGPASSWORD="$BIFI_PANEL_PASSWORD" mi-postgres \
        psql -h db -U "$BIFI_PANEL_USER" -d "$BIFI_DB" -tAc "$1" 2>&1
}
r=$(admin_sql "$BIFI_DB" "SELECT (SELECT count(*) FROM negocio.usuarios) || ' usuarios, ' || (SELECT count(*) FROM negocio.proyectos) || ' proyectos'")
if echo "$r" | grep -qE '^[1-9][0-9]* usuarios, [1-9][0-9]* proyectos$'; then bien "datos del panel cargados: $r"; else mal "datos del panel: '$r' (sudo ./instalar.sh bd)"; fi
r=$(panel_sql "SELECT count(*) FROM negocio.usuarios")
if echo "$r" | grep -qE '^[0-9]+$'; then bien "$BIFI_PANEL_USER lee usuarios ($r filas)"; else mal "$BIFI_PANEL_USER no lee usuarios: $r"; fi
for orden in "UPDATE negocio.usuarios SET hash = hash WHERE false" \
             "INSERT INTO negocio.usuarios SELECT * FROM negocio.usuarios WHERE false" \
             "DELETE FROM negocio.proyectos WHERE false" \
             "UPDATE negocio.proyectos SET titulo = titulo WHERE false" \
             "INSERT INTO negocio.usos (proyecto, usuario, maquina, nucleos, horas, fecha) SELECT proyecto, usuario, maquina, nucleos, horas, fecha FROM negocio.usos WHERE false" \
             "CREATE TABLE negocio.intrusa (x int)" \
             "DROP TABLE negocio.miembros"; do
    r=$(panel_sql "$orden")
    if echo "$r" | grep -qE "permission denied|must be owner"; then bien "rechazado: ${orden%% WHERE*}"
    else mal "$BIFI_PANEL_USER puede: $orden ($r)"; fi
done
r=$(servidor_sql "$IP_SERVIDOR" marta "$BIFI_MARTA_PASSWORD" 'SELECT count(*) FROM negocio.usuarios')
if echo "$r" | grep -q "permission denied"; then bien "marta (responsables) no lee las tablas de negocio"; else mal "marta lee usuarios: $r"; fi

# --- P2 · El administrador no entra por red ----------------------------------------------------
titulo "P2 · El administrador no entra por red"
r=$(docker exec -e PGPASSWORD="$POSTGRES_PASSWORD" mi-postgres psql -h db -U postgres -d postgres -tAc 'SELECT 1' 2>&1)
if echo "$r" | rechazado; then bien "postgres desde Compose: rechazado por pg_hba.conf"; else mal "postgres desde Compose: $r"; fi
r=$(servidor_sql "$IP_SERVIDOR" postgres "$POSTGRES_PASSWORD" 'SELECT 1')
if echo "$r" | rechazado; then bien "postgres por $IP_SERVIDOR:5432: rechazado por pg_hba.conf"; else mal "postgres por la IP del aula: $r"; fi
r=$(admin_sql postgres 'SELECT current_user')
if [ "$r" = postgres ]; then bien "postgres por socket dentro del contenedor (docker exec -u postgres): entra"; else mal "admin por socket: $r"; fi

# --- Qué IP ve el gestor -------------------------------------------------------------------
titulo "Qué IP ve el gestor (Maestro)"
IP_DESDE_AULA_IP=$(servidor_sql "$IP_SERVIDOR" marta "$BIFI_MARTA_PASSWORD" 'SELECT inet_client_addr()')
IP_DESDE_LOCALHOST=$(servidor_sql 127.0.0.1 marta "$BIFI_MARTA_PASSWORD" 'SELECT inet_client_addr()' | head -1)
echo "      desde Compose (contenedor panel)              -> ${IP_DESDE_COMPOSE:-?}"
echo "      desde el servidor a su IP del aula ($IP_SERVIDOR) -> $IP_DESDE_AULA_IP"
echo "      desde el servidor a 127.0.0.1                 -> $IP_DESDE_LOCALHOST"
echo "      desde otro equipo del aula                    -> su propia IP (prueba P3, a mano)"
echo "      redes de Compose que ve el contenedor (samenet):"
docker inspect -f '{{range $red, $c := .NetworkSettings.Networks}}        {{$red}}: {{$c.IPAddress}}/{{$c.IPPrefixLen}} (puerta {{$c.Gateway}}){{"\n"}}{{end}}' mi-postgres

# --- P4 · Nadie más entra ----------------------------------------------------------------------
titulo "P4 · Nadie más entra (última línea reject)"
if [ "$IP_DESDE_AULA_IP" = "$IP_SERVIDOR" ]; then
    # El gestor ve al servidor con su IP del aula: estas conexiones prueban las líneas del aula y el reject.
    r=$(servidor_sql "$IP_SERVIDOR" panel "$BIFI_PANEL_PASSWORD" 'SELECT 1')
    if echo "$r" | rechazado; then bien "panel desde el aula: rechazado"; else mal "panel desde el aula: $r"; fi
    r=$(PGPASSWORD="$DB_PASSWORD" PGCONNECT_TIMEOUT=5 psql -h "$IP_SERVIDOR" -U "$DB_USER" -d "$DB_NAME" -tAc 'SELECT 1' 2>&1)
    if echo "$r" | rechazado; then bien "$DB_USER (web) desde el aula: rechazado"; else mal "$DB_USER desde el aula: $r"; fi
    r=$(servidor_sql "$IP_SERVIDOR" nadie x 'SELECT 1')
    if echo "$r" | rechazado; then bien "usuario cualquiera desde el aula: rechazado"; else mal "usuario cualquiera: $r"; fi
    r=$(PGPASSWORD="$BIFI_MARTA_PASSWORD" PGCONNECT_TIMEOUT=5 psql -h "$IP_SERVIDOR" -U marta -d "$DB_NAME" -tAc 'SELECT 1' 2>&1)
    if echo "$r" | rechazado; then bien "marta a otra base que no es bifi: rechazado"; else mal "marta a $DB_NAME: $r"; fi
else
    echo "AVISO: el gestor no ve al servidor como $IP_SERVIDOR (ve '$IP_DESDE_AULA_IP'): P4 hay que probarlo"
    echo "       desde otro equipo del aula (db/README.md)."
fi

# --- P3 · Las redes del aula de pg_hba.conf son las de sede.env --------------------------------
titulo "P3 · Redes del aula en pg_hba.conf (la conexión desde otro equipo se prueba a mano)"
for grupo in investigadores responsables administracion; do
    for red in $REDES_AULA; do
        if grep -Eq "^host[[:space:]]+bifi[[:space:]]+\+$grupo[[:space:]]+$red[[:space:]]+scram-sha-256" db/conf/pg_hba.conf; then
            bien "el grupo $grupo puede entrar en bifi desde $red (REDES_AULA)"
        else
            mal "falta en db/conf/pg_hba.conf la línea de +$grupo para $red (está en REDES_AULA de sede.env)"
        fi
    done
done
r=$(admin_sql postgres "SELECT string_agg(g.rolname || ':' || g.rolcanlogin, ',')
                        FROM pg_auth_members m JOIN pg_roles g ON g.oid = m.roleid JOIN pg_roles u ON u.oid = m.member
                        WHERE u.rolname = 'marta'")
if [ "$r" = "responsables:false" ]; then bien "marta es miembro del grupo responsables (NOLOGIN)"; else mal "grupos de marta: '$r'"; fi

# --- C3 · pg_hba.conf: sin errores, sin puertas abiertas y con reject al final -----------------
titulo "pg_hba.conf tal como lo ha leído el gestor (pg_hba_file_rules)"
r=$(admin_sql postgres "SELECT count(*) FROM pg_hba_file_rules WHERE error IS NOT NULL")
if [ "$r" = 0 ]; then bien "ninguna línea con error de sintaxis"; else mal "$r líneas con error: SELECT line_number, error FROM pg_hba_file_rules WHERE error IS NOT NULL"; fi
r=$(admin_sql postgres "SELECT count(*) FROM pg_hba_file_rules WHERE type LIKE 'host%' AND auth_method NOT IN ('scram-sha-256', 'reject')")
if [ "$r" = 0 ]; then bien "por red solo hay scram-sha-256 o reject"; else mal "$r líneas de red con otro método"; fi
r=$(admin_sql postgres "SELECT type || ' ' || array_to_string(database, ',') || ' ' || array_to_string(user_name, ',') || ' ' || address || ' ' || auth_method
                        FROM pg_hba_file_rules WHERE type LIKE 'host%' AND 'postgres' = ANY (user_name)")
if [ "$r" = "host all postgres all reject" ]; then bien "postgres por red: solo la línea reject"; else mal "postgres por red: '$r'"; fi
r=$(admin_sql postgres "SELECT type || ' ' || array_to_string(database, ',') || ' ' || array_to_string(user_name, ',') || ' ' || address || ' ' || auth_method
                        FROM pg_hba_file_rules ORDER BY line_number DESC LIMIT 1")
if [ "$r" = "host all all all reject" ]; then bien "última línea: $r"; else mal "última línea: '$r'"; fi
r=$(admin_sql postgres "SELECT count(*) FROM pg_hba_file_rules WHERE type LIKE 'host%' AND auth_method <> 'reject'
                        AND NOT ('bifi' = ANY (database) OR '$DB_NAME' = ANY (database))")
if [ "$r" = 0 ]; then bien "por red solo se abre bifi (y la base de la web, desde Compose)"; else mal "$r líneas de red abren otras bases"; fi

# --- C2 · El 5432 solo está publicado en la IP del aula ----------------------------------------
titulo "Puerto 5432 publicado solo en $IP_SERVIDOR"
r=$(docker port mi-postgres 5432/tcp | sort -u | tr '\n' ' ')
if [ "$r" = "$IP_SERVIDOR:5432 " ]; then bien "docker port: $r"; else mal "docker port mi-postgres: '$r' (esperaba solo $IP_SERVIDOR:5432)"; fi
if echo "$IP_DESDE_LOCALHOST" | grep -qiE "refused|could not connect|Connection refused|rechaz"; then
    bien "127.0.0.1:5432 del servidor no lleva a la base (no está publicado ahí)"
else
    mal "127.0.0.1:5432 responde: '$IP_DESDE_LOCALHOST'"
fi

# --- P5 · Límite de conexiones -----------------------------------------------------------------
titulo "P5 · Límite de conexiones (marta: 2)"
for _ in 1 2; do
    servidor_sql "$IP_SERVIDOR" marta "$BIFI_MARTA_PASSWORD" 'SELECT pg_sleep(4)' >/dev/null &
done
sleep 1
r=$(servidor_sql "$IP_SERVIDOR" marta "$BIFI_MARTA_PASSWORD" 'SELECT 1')
wait
if echo "$r" | grep -q 'too many connections for role "marta"'; then bien "tercera conexión: too many connections for role"; else mal "tercera conexión: $r"; fi
r=$(admin_sql postgres 'SHOW max_connections')
if [ "$r" = 60 ]; then bien "max_connections = 60"; else mal "max_connections = $r"; fi

# --- P6 · statement_timeout --------------------------------------------------------------------
titulo "P6 · statement_timeout (5 s)"
r=$(servidor_sql "$IP_SERVIDOR" marta "$BIFI_MARTA_PASSWORD" 'SELECT pg_sleep(6)')
if echo "$r" | grep -q "canceling statement due to statement timeout"; then bien "marta: consulta de 6 s cortada a los 5 s"; else mal "marta pg_sleep(6): $r"; fi
r=$(panel_sql 'SELECT pg_sleep(6)')
if echo "$r" | grep -q "canceling statement due to statement timeout"; then bien "panel (desde Compose): consulta de 6 s cortada a los 5 s"; else mal "panel pg_sleep(6): $r"; fi
r=$(admin_sql postgres "SELECT string_agg(rolname || '=' || array_to_string(rolconfig, ';'), ' ' ORDER BY rolname)
                        FROM pg_roles WHERE rolname IN ('panel', 'marta')")
if echo "$r" | grep -q "panel=.*idle_in_transaction_session_timeout=15s" && echo "$r" | grep -q "marta=.*idle_in_transaction_session_timeout=60s"; then
    bien "idle_in_transaction_session_timeout por usuario: $r"
else
    mal "ajustes por usuario: $r"
fi
r=$(admin_sql postgres 'SHOW idle_in_transaction_session_timeout')
if [ "$r" = 10min ]; then bien "idle_in_transaction_session_timeout global = 10min"; else mal "idle_in_transaction_session_timeout global = $r"; fi

# --- P8 · psql service=bifi con .pgpass en 600 -------------------------------------------------
titulo "P8 · psql service=bifi con ~/.pgpass (usuario $USUARIO_SO)"
CASA=$(getent passwd "$USUARIO_SO" | cut -d: -f6)
permisos=$(stat -c %a "$CASA/.pgpass" 2>/dev/null || echo "no existe")
if [ "$permisos" = 600 ]; then bien "$CASA/.pgpass en modo 600"; else mal "$CASA/.pgpass: $permisos"; fi
r=$(sudo -H -u "$USUARIO_SO" psql service=bifi -w -tAc 'SELECT current_user' 2>&1)
if [ "$r" = marta ]; then bien "psql service=bifi entra como marta sin pedir contraseña"; else mal "psql service=bifi: $r"; fi

# Contraprueba: con permisos 644 psql NO usa el fichero (avisa y, con -w, no puede pedir la contraseña).
# Se deja otra vez en 600 pase lo que pase.
if [ "$permisos" = 600 ]; then
    chmod 644 "$CASA/.pgpass"
    r=$(sudo -H -u "$USUARIO_SO" psql service=bifi -w -tAc 'SELECT current_user' 2>&1)
    chmod 600 "$CASA/.pgpass"
    if echo "$r" | grep -q "has group or world access" && echo "$r" | grep -qi "no password supplied\|password authentication failed"; then
        bien ".pgpass en 644: psql lo ignora (\"has group or world access\") y no entra; vuelto a 600"
    else
        mal ".pgpass en 644: $r"
    fi
fi
if [ -z "$(find . -name .pgpass -o -name pgpass.conf)" ]; then bien "no hay ningún .pgpass dentro del repositorio"; else mal "hay un .pgpass dentro del repositorio"; fi

# --- ASGBD RA3 · Control de acceso a bifi (Q1–Q12) ---------------------------------------------
# Cada persona entra con SU cuenta por red (scram-sha-256), desde el servidor a su IP del aula: para el
# gestor es un equipo más del aula. (127.0.0.1 no sirve: el 5432 no está publicado ahí, ASGBD RA2.)
titulo "RA3 · Control de acceso a bifi"
como() {                         # como <usuario> <clave> <sql>
    servidor_sql "$IP_SERVIDOR" "$1" "$2" "$3"
}
denegado() { grep -qE "permission denied|must be owner"; }

# Q1 · Un investigador ve su consumo, sin escribir el esquema (search_path) y solo el suyo (current_user)
r=$(como ana "$BIFI_ANA_PASSWORD" "SELECT string_agg(DISTINCT usuario, ',') || ' ' || count(*) FROM mi_consumo")
if echo "$r" | grep -qE '^ana [1-9][0-9]*$'; then bien "Q1 ana: mi_consumo sin prefijo, solo sus filas ($r)"; else mal "Q1 ana mi_consumo: '$r'"; fi

# Q2 · …y nada más: ni las tablas ni las vistas sin filtrar
for objeto in negocio.usos negocio.uso negocio.consumo negocio.proyectos; do
    r=$(como ana "$BIFI_ANA_PASSWORD" "SELECT count(*) FROM $objeto")
    if echo "$r" | denegado; then bien "Q2 ana: $objeto → permission denied"; else mal "Q2 ana lee $objeto: $r"; fi
done

# Q3 · Un responsable ve la factura de SUS proyectos
r=$(como marta "$BIFI_MARTA_PASSWORD" "SELECT string_agg(DISTINCT responsable, ',') || ' ' || string_agg(proyecto, ',' ORDER BY proyecto) FROM factura")
if echo "$r" | grep -qE '^marta [A-Z]{3}-[0-9]{4}'; then bien "Q3 marta: factura solo de sus proyectos ($r)"; else mal "Q3 marta factura: '$r'"; fi

# Q4 · …pero no el consumo de cada persona ni la factura de todos
for objeto in mi_consumo negocio.factura_proyecto negocio.usos; do
    r=$(como marta "$BIFI_MARTA_PASSWORD" "SELECT count(*) FROM $objeto")
    if echo "$r" | denegado; then bien "Q4 marta: $objeto → permission denied"; else mal "Q4 marta lee $objeto: $r"; fi
done

# Q5 · Administración: lo ve todo (menos los hashes) y da de alta proyectos, pero no borra ni cambia
r=$(como cesar "$BIFI_CESAR_PASSWORD" "SELECT count(*) FROM negocio.proyectos")
if echo "$r" | grep -qE '^[1-9][0-9]*$'; then bien "Q5 cesar lee negocio.proyectos ($r)"; else mal "Q5 cesar proyectos: $r"; fi
r=$(como cesar "$BIFI_CESAR_PASSWORD" "SELECT usuario, nombre, perfil FROM negocio.usuarios LIMIT 1")
if ! echo "$r" | grep -qiE "error|denied"; then bien "Q5 cesar lee usuario, nombre y perfil"; else mal "Q5 cesar usuarios: $r"; fi
r=$(como cesar "$BIFI_CESAR_PASSWORD" "SELECT hash FROM negocio.usuarios LIMIT 1")
if echo "$r" | denegado; then bien "Q5 cesar NO lee los hashes (permiso por columnas)"; else mal "Q5 cesar lee hash: $r"; fi
r=$(como cesar "$BIFI_CESAR_PASSWORD" "BEGIN; INSERT INTO negocio.proyectos VALUES ('QQQ-0005', 'Prueba Q5 que se deshace', 'marta', 'academica'); ROLLBACK;")
if ! echo "$r" | grep -qiE "error|denied"; then bien "Q5 cesar puede dar de alta un proyecto (se deshace con ROLLBACK)"; else mal "Q5 cesar INSERT: $r"; fi
for orden in "DELETE FROM negocio.proyectos WHERE false" "UPDATE negocio.usos SET horas = horas WHERE false"; do
    r=$(como cesar "$BIFI_CESAR_PASSWORD" "$orden")
    if echo "$r" | denegado; then bien "Q5 cesar: ${orden%% WHERE*} → permission denied"; else mal "Q5 cesar puede: $orden ($r)"; fi
done

# Q6 · panel: sin DELETE en los usos, sin crear ni borrar tablas en negocio (no es dueño de nada ahí)
for orden in "DELETE FROM negocio.usos WHERE false" "DELETE FROM negocio.uso WHERE false" \
             "UPDATE negocio.proyectos SET titulo = titulo WHERE false" \
             "CREATE TABLE negocio.q6 (x int)" "DROP TABLE negocio.usos" "DROP VIEW negocio.consumo"; do
    r=$(panel_sql "$orden")
    if echo "$r" | denegado; then bien "Q6 panel: ${orden%% WHERE*} → rechazado"; else mal "Q6 panel puede: $orden ($r)"; fi
done

# Q7 · panel sí es dueño de su esquema: crea y borra ahí
r=$(panel_sql "CREATE TABLE panel.q7 (x int); DROP TABLE panel.q7;")
if ! echo "$r" | grep -qiE "error|denied"; then bien "Q7 panel crea y borra tablas en el esquema panel"; else mal "Q7 panel en su esquema: $r"; fi

# Q8 · PUBLIC no tiene nada: ni CONNECT en bifi ni ningún permiso en los esquemas (grantee 0 = PUBLIC)
r=$(admin_sql bifi "SELECT (SELECT count(*) FROM pg_database d, aclexplode(d.datacl) a WHERE d.datname = 'bifi' AND a.grantee = 0)
                        + (SELECT count(*) FROM pg_namespace n, aclexplode(coalesce(n.nspacl, acldefault('n', n.nspowner))) a
                           WHERE n.nspname IN ('public', 'negocio', 'panel') AND a.grantee = 0)")
if [ "$r" = 0 ]; then bien "Q8 PUBLIC sin CONNECT en bifi ni permisos en public, negocio y panel"; else mal "Q8 PUBLIC tiene $r permisos"; fi

# Q9 · Dueños: bifi_dueno (sin login) de negocio y todo su contenido; panel, de su esquema
r=$(admin_sql bifi "SELECT pg_get_userbyid(n.nspowner) || ' ' ||
                        (SELECT count(*) FROM pg_class c WHERE c.relnamespace = n.oid AND c.relkind IN ('r','v','m','p','S')
                           AND pg_get_userbyid(c.relowner) <> 'bifi_dueno') || ' ' ||
                        (SELECT pg_get_userbyid(nspowner) FROM pg_namespace WHERE nspname = 'panel') || ' ' ||
                        (SELECT rolcanlogin FROM pg_roles WHERE rolname = 'bifi_dueno')
                    FROM pg_namespace n WHERE n.nspname = 'negocio'")
if [ "$r" = "bifi_dueno 0 $BIFI_PANEL_USER false" ]; then bien "Q9 negocio y todo lo suyo de bifi_dueno (NOLOGIN); panel de $BIFI_PANEL_USER"; else mal "Q9 dueños: '$r'"; fi

# Q10 · Ningún permiso directo a una persona: todo les llega por su grupo
r=$(admin_sql bifi "SELECT (SELECT count(*) FROM information_schema.table_privileges
                            WHERE grantee IN ('ana','luis','marta','jorge','cesar'))
                        + (SELECT count(*) FROM information_schema.column_privileges
                            WHERE grantee IN ('ana','luis','marta','jorge','cesar'))
                        + (SELECT count(*) FROM pg_database d, aclexplode(d.datacl) a
                            WHERE d.datname = 'bifi' AND pg_get_userbyid(a.grantee) IN ('ana','luis','marta','jorge','cesar'))")
if [ "$r" = 0 ]; then bien "Q10 ningún GRANT directo a ana, luis, marta, jorge ni cesar"; else mal "Q10 hay $r permisos directos a personas"; fi

# Q11 · Cuentas: resp_demo ya no existe; cada persona en su grupo, con caducidad y search_path
r=$(admin_sql postgres "SELECT count(*) FROM pg_roles WHERE rolname = 'resp_demo'")
if [ "$r" = 0 ]; then bien "Q11 resp_demo ya no existe"; else mal "Q11 resp_demo sigue existiendo"; fi
r=$(admin_sql postgres "SELECT string_agg(u.rolname || ':' || g.rolname || ':' || u.rolvaliduntil::date, ' ' ORDER BY u.rolname)
                        FROM pg_roles u JOIN pg_auth_members m ON m.member = u.oid JOIN pg_roles g ON g.oid = m.roleid
                        WHERE u.rolname IN ('ana','luis','marta','jorge','cesar')")
if [ "$r" = "ana:investigadores:2027-06-30 cesar:administracion:2027-06-30 jorge:responsables:2027-06-30 luis:investigadores:2027-06-30 marta:responsables:2027-06-30" ]; then
    bien "Q11 grupos y caducidad: $r"
else
    mal "Q11 grupos y caducidad: '$r'"
fi
r=$(como ana "$BIFI_ANA_PASSWORD" "SHOW search_path")
if [ "$r" = "negocio, public" ]; then bien "Q11 search_path de ana: $r"; else mal "Q11 search_path de ana: '$r'"; fi

# Q12 · Un intento fallido queda en el registro del gestor (log_connections)
desde=$(date -u +%Y-%m-%dT%H:%M:%SZ)
como ana "contraseña-mala-q12" 'SELECT 1' >/dev/null
sleep 1
r=$(docker logs --since "$desde" mi-postgres 2>&1 | grep -E 'password authentication failed for user "ana"|connection received' | head -3)
if echo "$r" | grep -q 'password authentication failed for user "ana"'; then
    bien "Q12 el intento fallido de ana está en docker compose logs db:"; echo "$r" | sed 's/^/      /'
else
    mal "Q12 no aparece el intento fallido en el registro"
fi

# --- stop_grace_period (solo con "parada") -----------------------------------------------------
esperar_sana() {
    for _ in $(seq 1 60); do
        [ "$(docker inspect -f '{{.State.Health.Status}}' mi-postgres 2>/dev/null)" = healthy ] && return 0
        sleep 1
    done
    return 1
}

if [ "${1:-}" = parada ]; then
    titulo "stop_grace_period"
    echo "      Docker esperará: $(docker inspect -f '{{.Config.StopTimeout}}' mi-postgres) s; señal: $(docker inspect -f '{{.Config.StopSignal}}' mi-postgres)"
    desde=$(date -u +%Y-%m-%dT%H:%M:%SZ)
    inicio=$(date +%s)
    docker compose stop db >/dev/null 2>&1
    echo "      La parada ha tardado $(( $(date +%s) - inicio )) s"
    docker logs --since "$desde" mi-postgres 2>&1 | grep -E "fast shutdown request|database system is shut down" | sed 's/^/      /'
    desde=$(date -u +%Y-%m-%dT%H:%M:%SZ)
    docker compose start db >/dev/null 2>&1
    esperar_sana || mal "la base no vuelve a estar healthy"
    if docker logs --since "$desde" mi-postgres 2>&1 | grep -q "not properly shut down"; then
        mal "el arranque ha necesitado recuperación: la parada no fue limpia"
    else
        bien "parada limpia: el siguiente arranque no necesita recuperación"
    fi
fi

echo
if [ "$FALLOS" -eq 0 ]; then echo "=== ASGBD RA2: todas las pruebas automáticas correctas (falta P3 desde otro equipo) ==="
else echo "=== ASGBD RA2: HAY PRUEBAS FALLIDAS ==="; fi
exit "$FALLOS"
