# Comprobaciones de la sede Huesca

Cada prueba tiene **la orden**, **la salida esperada** y **dónde mirar si falla**.
Se ejecutan desde la carpeta del proyecto, en el servidor, después de `sudo ./instalar.sh`.

## Preparación (una vez por terminal)

```bash
cd ~/sede                               # la carpeta donde clonaste el proyecto
set -a; source sede.env; source .env; set +a
IP_AULA_SOLO=${IP_AULA%/*}              # 192.168.6.105  (IP_AULA lleva la máscara /24)
```

Estas dos líneas dan los valores que usan las órdenes: `$DOMINIO`, `$IP_AULA_SOLO`, `$DB_NAME`, `$DB_USER`…
Para mirar un registro de un contenedor: `docker logs <contenedor>` (o `docker compose logs <servicio>`).

## Índice de pruebas y dónde mirar si fallan

| Nº | Prueba | Si falla |
|---|---|---|
| 1 | Instalación completa y repetible | La última línea `FALLO ...` de `instalar.sh` dice qué fase; `scripts/` y `instalar.sh` |
| 2 | `compose.yaml` válido y con versión fija | La línea que indica `docker compose config`; `compose.yaml`; `.env` incompleto |
| 3 | Los seis servicios en marcha | `docker logs <contenedor>` del que no esté `running` |
| 4 | La base solo se publica en la IP del aula | `compose.yaml`, servicio `db`: `ports:` con `${DB_IP_AULA}`; `DB_IP_AULA` en `.env` |
| 5 | Base inicializada con sus filas | `docker compose logs db` y los ficheros de `db/init/` (`01_esquema.sql`, `02_datos.sql`) |
| 6 | El usuario de la web no puede borrar | `db/init/03_usuario_web.sh` y `docker compose logs db` |
| 7 | Registro de arranque, conexiones y errores | `compose.yaml` (línea `command:` del servicio `db`) |
| 8 | Copia de seguridad restaurada en otro PostgreSQL | La salida de `pg_dump`; `docker logs pg-temporal` |
| 9 | Los datos sobreviven a un reinicio | Volumen `datos` en `compose.yaml`; `docker volume ls` |
| 10 | La web responde por su nombre | `docker logs mi-apache`; `web/huesca.conf` |
| 11 | Página de estado con el número de filas | `web/www/estado.php`; `docker logs mi-apache` |
| 12 | La intranet exige contraseña | `secretos/intranet.htpasswd` (lo genera la fase `web` desde `.env`); `web/huesca.conf` |
| 13 | BIND responde con autoridad | `docker logs mi-bind9`; `generado/dns/named.conf.local` |
| 14 | El aula resuelve nombres externos | `dns/named.conf.local.tpl` (vista `aula`: `recursion yes`); salida a Internet del servidor |
| 15 | Registros `MX` y `CNAME` | `dns/aula/db.directa.tpl` y `dns/interna/db.directa.tpl` |
| 16 | Transferencia de zona firmada con TSIG | `generado/tsig.conf`; `dns/named.conf.local.tpl` (`allow-transfer`) |
| 17 | El DNS secundario recibe las zonas | `docker logs` del nodo en GNS3; `generado/dns-secundario/named.conf.local` |
| 18 | OpenLDAP responde y conserva los datos | `docker logs ldap`; `ldif/` |
| 19 | LAM responde | `docker logs lam` |
| 20 | Entrega en Git: etiqueta `despliegue` | `git tag -n1`; `git ls-remote --tags origin` |
| 21 | Sin contraseñas ni copias en el repositorio | `.gitignore`; `git ls-files` |
| P1–P8 | La base del BIFI abre a clientes de fuera (ASGBD RA2) | Apartado G; `db/README.md`; `sudo ./db/pruebas/probar.sh` |
| Q1–Q12 | Control de acceso a `bifi` (ASGBD RA3) | Apartado H; `db/privilegios.sql`; `docs/db/privilegios.md`; `sudo ./db/pruebas/probar.sh` |

---

## A · Despliegue y contenedores

### 1. Instalación completa y repetible

```bash
sudo ./instalar.sh; echo "código: $?"
sudo ./instalar.sh; echo "código: $?"
```

Salida esperada (las dos veces; entre medias aparecen muchas líneas `OK ...`):

```
=== TODO CORRECTO ===
código: 0
```

Al repetirlo no se pierde ningún dato: ni filas de la base, ni usuarios de LDAP, ni repositorios de Forgejo.

### 2. `compose.yaml` válido y con versión fija

```bash
docker compose config -q && echo bien
grep -n 'image:' compose.yaml
grep -c latest compose.yaml
```

```
bien
26:    image: postgres:16        (el número de línea puede variar)
...    image: codeberg.org/forgejo/forgejo:1.21
...    image: internetsystemsconsortium/bind9:9.18
...    image: osixia/openldap:1.5.0
...    image: ldapaccountmanager/lam:9.0
0
```

Cinco imágenes, todas con etiqueta de versión, y `0` apariciones de `latest`. La imagen de la web
se construye con `web/Dockerfile` (`php:8.2-apache`).

### 3. Los seis servicios en marcha

```bash
docker compose ps --format 'table {{.Service}}\t{{.State}}'
docker inspect -f '{{.State.Health.Status}}' mi-postgres
```

```
SERVICE   STATE
db        running
dns       running
git       running
lam       running
ldap      running
web       running
healthy
```

### 4. La base solo se publica en la IP del aula

Desde ASGBD RA2 la base **sí** se publica, para que el responsable entre desde el aula, pero solo en la IP
del servidor en el aula, no en todas las interfaces. Quién entra lo filtra después `pg_hba.conf` (apartado G).

```bash
docker port mi-postgres
ss -ltn | grep ':5432 '
```

```
5432/tcp -> 192.168.6.105:5432
LISTEN 0      4096   192.168.6.105:5432      0.0.0.0:*
```

Ninguna línea con `0.0.0.0:5432` ni `[::]:5432`.

---

## B · Base de datos

### 5. Base inicializada con sus filas

```bash
docker compose exec -T db psql -U postgres -d "$DB_NAME" -c 'SELECT count(*) FROM inventario'
```

```
 count
-------
    20
(1 row)
```

La inicialización la hace la carpeta `db/` al crear el volumen por primera vez, sin pasos manuales.

### 6. El usuario de la web no puede borrar

```bash
docker compose exec -T db psql -U "$DB_USER" -d "$DB_NAME" -c 'SELECT count(*) FROM inventario'
docker compose exec -T db psql -U "$DB_USER" -d "$DB_NAME" -c 'DELETE FROM inventario WHERE id = 1'
```

```
 count
-------
    20
(1 row)

ERROR:  permission denied for table inventario
```

Puede leer, insertar y editar (la web funciona), pero no borrar. El administrador `postgres` es el dueño de la tabla.

### 7. Registro de arranque, conexiones y errores

```bash
docker compose logs db | grep "ready to accept connections"
docker compose logs db | grep "connection authorized"
docker compose exec -T web php -r '@pg_connect("host=db dbname=".getenv("DB_NAME")." user=".getenv("DB_USER")." password=mala");'
docker compose logs db | grep "password authentication failed"
```

Salida esperada (varía la fecha y el número entre corchetes):

```
... LOG:  database system is ready to accept connections
... LOG:  connection authorized: user=<DB_USER> database=<DB_NAME> ...
... FATAL:  password authentication failed for user "<DB_USER>"
```

Con `log_connections=on` también aparece `connection received: host=... port=...` en cada conexión.

### 8. Copia de seguridad restaurada en otro PostgreSQL

```bash
docker compose exec -T db pg_dump -U postgres --no-owner --no-privileges "$DB_NAME" > /tmp/copia.sql
docker run -d --name pg-temporal -e POSTGRES_PASSWORD=temporal postgres:16
sleep 10                                              # el PostgreSQL temporal tarda unos segundos
docker exec pg-temporal createdb -U postgres "$DB_NAME"
docker exec -i pg-temporal psql -q -U postgres -d "$DB_NAME" < /tmp/copia.sql
docker exec pg-temporal psql -U postgres -d "$DB_NAME" -tc 'SELECT count(*) FROM inventario'
docker rm -f pg-temporal && rm /tmp/copia.sql
```

La penúltima orden escribe el mismo número de filas que la base original:

```
    20
```

### 9. Los datos sobreviven a un reinicio

```bash
docker compose exec -T db psql -U postgres -d "$DB_NAME" -c "INSERT INTO inventario (nombre) VALUES ('prueba-persistencia')"
docker compose rm -sf web db && docker compose up -d web
sleep 10
docker compose exec -T db psql -U postgres -d "$DB_NAME" -tc 'SELECT count(*) FROM inventario'
```

```
    21
```

La fila de prueba sigue ahí: el volumen `datos` no se borra al parar y recrear los contenedores.
Para volver a las filas iniciales (esto **sí** borra los datos de la base):

```bash
sudo ./instalar.sh reiniciar bd --si
docker compose exec -T db psql -U postgres -d "$DB_NAME" -tc 'SELECT count(*) FROM inventario'
```

```
    20
```

---

## C · Web

### 10. La web responde por su nombre

```bash
curl -s -o /dev/null -w '%{http_code}\n' -H "Host: www.$DOMINIO" "http://$IP_AULA_SOLO/"
```

```
200
```

### 11. Página de estado con el número de filas

```bash
curl -s -H "Host: www.$DOMINIO" "http://$IP_AULA_SOLO/estado.php"
```

```
ESTADO: OK
Servidor web: Apache/2.4.xx (Debian) / PHP 8.2.xx
Base de datos: <DB_NAME> (usuario <DB_USER>)
Filas en inventario: 20
```

(`xx` cambia según la versión de la imagen.) Si la base no responde, la página da código `500` y `ESTADO: ERROR`.

### 12. La intranet exige contraseña

```bash
curl -s -o /dev/null -w '%{http_code}\n' -H "Host: intranet.$DOMINIO" "http://$IP_AULA_SOLO/"
curl -s -o /dev/null -w '%{http_code}\n' -u "$INTRANET_USUARIO:$INTRANET_CLAVE" -H "Host: intranet.$DOMINIO" "http://$IP_AULA_SOLO/"
```

```
401
200
```

`401` sin usuario y `200` con las credenciales de `.env`. El fichero de contraseñas no está en el repositorio.

---

## D · DNS

### 13. BIND responde con autoridad

```bash
dig @"$IP_AULA_SOLO" "www.$DOMINIO"
```

Líneas que deben aparecer (el resto cambia):

```
;; flags: qr aa rd ra; QUERY: 1, ANSWER: 2, AUTHORITY: 0, ADDITIONAL: 1
;; ANSWER SECTION:
www.huesca.empresa.lan.         604800  IN  CNAME   servidor.huesca.empresa.lan.
servidor.huesca.empresa.lan.    604800  IN  A       192.168.6.105
```

La bandera `aa` indica respuesta con autoridad. La configuración se valida con:

```bash
docker run --rm -v "$PWD/generado/dns:/etc/bind:ro" --entrypoint named-checkconf \
    internetsystemsconsortium/bind9:9.18 -z /etc/bind/named.conf
```

```
zone huesca.empresa.lan/IN: loaded serial 2026110407     (el serial es la fecha y hora)
zone 2.10.in-addr.arpa/IN: loaded serial 2026110407
zone huesca.empresa.lan/IN: loaded serial 2026110407
```

### 14. El aula resuelve nombres externos

```bash
dig +short @"$IP_AULA_SOLO" example.com
```

Escribe una o más direcciones IP (el servidor reenvía a 8.8.8.8 y 1.1.1.1). Si no escribe nada,
el servidor no tiene salida a Internet o la vista `aula` no tiene la recursión activa.

### 15. Registros `MX` y `CNAME`

```bash
dig +short @"$IP_AULA_SOLO" MX "$DOMINIO"
dig +short @"$IP_AULA_SOLO" CNAME "www.$DOMINIO"
```

```
10 correo.huesca.empresa.lan.
servidor.huesca.empresa.lan.
```

`www` es un alias (`CNAME`) de `servidor`, y el `MX` apunta a `correo`, que es un registro `A`, nunca a un alias.

### 16. Transferencia de zona firmada con TSIG

```bash
dig @127.0.0.1 AXFR "$DOMINIO"                                       # sin clave
dig @127.0.0.1 AXFR "$DOMINIO" -k generado/dns/tsig.conf             # con la clave
```

```
; Transfer failed.
```

```
;; XFR size: 17 records (messages 1, bytes 527)
```

Sin la clave, el servidor rechaza la transferencia. Con ella, entrega la zona completa (el número de registros crece si se añaden nombres).
La clave está en `generado/tsig.conf`, que no va a Git.

### 17. El DNS secundario recibe las zonas

```bash
dig +short @"$IP_DNS_SECUNDARIO" "www.$DOMINIO"
diff <(dig +short @127.0.0.1 SOA "$DOMINIO") <(dig +short @"$IP_DNS_SECUNDARIO" SOA "$DOMINIO") && echo "mismo serial"
```

```
servidor.huesca.empresa.lan.
10.2.0.1
mismo serial
```

Necesita el proyecto de GNS3 arrancado (`sudo ./instalar.sh gns3`) y el puente `br-virtual` activo.

---

## E · Directorio (OpenLDAP y LAM)

### 18. OpenLDAP responde y conserva los datos

```bash
docker exec ldap ldapsearch -x -H ldap://localhost -D "cn=admin,dc=huesca,dc=empresa,dc=lan" \
    -w "$LDAP_ADMIN_PASSWORD" -b "dc=huesca,dc=empresa,dc=lan" -LLL dn | grep -c '^dn:'
```

```
16
```

Son los 14 elementos de `ldif/` más la raíz del directorio y el administrador. Tras repetir `sudo ./instalar.sh`
debe salir el mismo número: la instalación no borra LDAP (solo lo hace `reiniciar ldap --si`).

### 19. LAM responde

```bash
curl -sL -o /dev/null -w '%{http_code}\n' http://localhost:8080/
```

```
200
```

---

## F · Entrega en Git

### 20. Etiqueta `despliegue`

```bash
git tag -n1 despliegue
git ls-remote --tags origin despliegue
```

```
despliegue      Entrega del despliegue
<hash>  refs/tags/despliegue
<hash>  refs/tags/despliegue^{}
```

Las dos líneas finales (la etiqueta y su versión «pelada» `^{}`) indican que es una etiqueta **anotada** y que está publicada en GitHub.

### 21. Sin contraseñas ni copias en el repositorio

```bash
git ls-files | grep -Ei '(^|/)\.env$|htpasswd|dump|tsig|\.zip$'
git ls-files sede.env
git check-ignore .env secretos generado restauracion
```

La primera orden no escribe nada. Las otras dos escriben:

```
sede.env
.env
secretos
generado
restauracion
```

`sede.env` sí está en Git (no tiene secretos y `instalar.sh` lo necesita al clonar); las contraseñas y la clave TSIG, no.

---

## G · La base del BIFI abre a clientes de fuera (ASGBD RA2)

Casi todas las lanza un solo script (no para la base salvo con `parada`):

```bash
sudo ./db/pruebas/probar.sh            # P1, P2, P4–P8, pg_hba_file_rules, puerto, .pgpass 644/600
sudo ./db/pruebas/probar.sh parada     # además, la parada limpia (stop_grace_period)
```

> **Salidas reales: pendientes.** Lo de abajo es la salida **esperada**. Hay que lanzar las órdenes en la VM
> y pegar debajo de cada una lo que devuelve, con la fecha.

### P1 · El panel entra en `bifi` desde Compose

```bash
docker exec panel php /var/www/panel/pruebas/estado-bifi.php
```

```
usuario: panel
base: bifi
IP que ve el gestor: 172.x.x.x          (una IP de la red de Compose)
```

Salida real: *pendiente*

### P2 · El administrador no entra por red

```bash
docker exec -e PGPASSWORD="$POSTGRES_PASSWORD" mi-postgres psql -h db -U postgres -d postgres -c 'SELECT 1'
PGPASSWORD="$POSTGRES_PASSWORD" psql -h "$IP_AULA_SOLO" -U postgres -d postgres -c 'SELECT 1'
docker compose exec -u postgres db psql -tAc 'SELECT current_user'
```

```
psql: error: … FATAL:  pg_hba.conf rejects connection for host "172.x.x.x", user "postgres", database "postgres", no encryption
psql: error: … FATAL:  pg_hba.conf rejects connection for host "192.168.6.105", user "postgres", database "postgres", no encryption
postgres
```

Por red, rechazado venga de donde venga; por socket dentro del contenedor (`peer`), sí.

Salida real: *pendiente*

### P3 · Una persona entra desde otro equipo del aula (a mano)

En un equipo del aula con `psql`:

```bash
psql -h 192.168.6.105 -U marta -d bifi -c "SELECT current_user, inet_client_addr()"
```

```
 current_user | inet_client_addr
--------------+------------------
 marta        | 192.168.6.xx       (la IP de ese equipo)
```

Salida real: *pendiente*

### P4 · Nadie más entra (última línea `reject`)

Desde ese mismo equipo del aula (o desde el servidor a su IP del aula, que el gestor ve como un equipo más):

```bash
psql -h 192.168.6.105 -U panel -d bifi            # el panel desde el aula
psql -h 192.168.6.105 -U marta -d "$DB_NAME"      # una persona a otra base
psql -h 192.168.6.105 -U nadie -d bifi            # un usuario cualquiera
```

```
FATAL:  pg_hba.conf rejects connection for host "192.168.6.xx", user "panel", database "bifi", no encryption
FATAL:  pg_hba.conf rejects connection for host "192.168.6.xx", user "marta", database "<DB_NAME>", no encryption
FATAL:  pg_hba.conf rejects connection for host "192.168.6.xx", user "nadie", database "bifi", no encryption
```

Y las reglas tal como las ha leído el gestor, sin errores y con el `reject` al final:

```bash
docker compose exec -u postgres db psql -c \
  "SELECT line_number, type, database, user_name, address, auth_method, error FROM pg_hba_file_rules"
```

```
 line_number | type  |  database   |     user_name     |  address   | auth_method   | error
-------------+-------+-------------+-------------------+------------+---------------+-------
          19 | local | {all}       | {postgres}        |            | peer          |
          22 | local | {all}       | {all}             |            | scram-sha-256 |
          25 | host  | {all}       | {postgres}        | all        | reject        |
          28 | host  | {bifi}      | {panel}           | samenet    | scram-sha-256 |
          31 | host  | {<DB_NAME>} | {<DB_USER>}       | samenet    | scram-sha-256 |
          36 | host  | {bifi}      | {+investigadores} | 192.168.6.0 | scram-sha-256 |
          37 | host  | {bifi}      | {+investigadores} | 192.168.8.0 | scram-sha-256 |
          38 | host  | {bifi}      | {+investigadores} | 192.168.2.0 | scram-sha-256 |
          39 | host  | {bifi}      | {+responsables}   | 192.168.6.0 | scram-sha-256 |
         …   (lo mismo con +responsables y +administracion para las tres redes: 9 líneas en total)
          48 | host  | {all}       | {all}             | all        | reject        |
```

(Los números de línea dependen de los comentarios de la plantilla.)

Salida real: *pendiente*

### P5 · Límite de conexiones

```bash
for i in 1 2; do psql service=bifi -c 'SELECT pg_sleep(4)' >/dev/null & done; sleep 1
psql service=bifi -c 'SELECT 1'; wait
docker compose exec -u postgres db psql -tAc 'SHOW max_connections'
```

```
psql: error: … FATAL:  too many connections for role "marta"
60
```

Salida real: *pendiente*

### P6 · `statement_timeout` e `idle_in_transaction_session_timeout`

```bash
psql service=bifi -c 'SELECT pg_sleep(6)'
docker exec -e PGPASSWORD="$BIFI_PANEL_PASSWORD" mi-postgres psql -h db -U panel -d bifi -c 'SELECT pg_sleep(6)'
docker compose exec -u postgres db psql -c "SELECT rolname, rolconfig FROM pg_roles WHERE rolname IN ('panel','marta')"
```

```
ERROR:  canceling statement due to statement timeout
ERROR:  canceling statement due to statement timeout
  rolname  |                            rolconfig
-----------+-----------------------------------------------------------------
 panel     | {statement_timeout=5s,idle_in_transaction_session_timeout=15s}
 marta     | {statement_timeout=5s,idle_in_transaction_session_timeout=60s,"search_path=negocio, public"}
```

Salida real: *pendiente*

### P7 · `bifi` en UTF-8, colación ICU española, zona y PUBLIC

```bash
docker compose exec -u postgres db psql -l | grep bifi
docker compose exec -u postgres db psql -d bifi -tAc 'SHOW timezone'
docker compose exec -u postgres db psql -d bifi -tAc \
  "SELECT string_agg(x, ' ' ORDER BY x) FROM (VALUES ('oso'),('ñu'),('nube'),('Ávila')) t(x)"
```

```
 bifi | postgres | UTF8 | icu | es_ES.UTF-8 | es_ES.UTF-8 | es-ES | | postgres=CTc/postgres+
      |          |      |     |             |             |       | | panel=c/postgres     +
      |          |      |     |             |             |       | | investigadores=c/postgres+
      |          |      |     |             |             |       | | responsables=c/postgres+
      |          |      |     |             |             |       | | administracion=c/postgres
Europe/Madrid
Ávila nube ñu oso
```

Ninguna entrada `=Tc/postgres` (PUBLIC sin nada).

Salida real: *pendiente*

### P8 · `psql service=bifi` con `.pgpass` (600 sí, 644 no)

```bash
ls -l ~/.pgpass ~/.pg_service.conf
psql service=bifi -c 'SELECT current_user'
chmod 644 ~/.pgpass
psql service=bifi -w -c 'SELECT current_user'
chmod 600 ~/.pgpass
```

```
-rw------- 1 <usuario> <usuario> … /home/<usuario>/.pgpass
-rw------- 1 <usuario> <usuario> … /home/<usuario>/.pg_service.conf
 current_user
--------------
 marta
WARNING: password file "/home/<usuario>/.pgpass" has group or world access; permissions should be u=rw (0600) or less
psql: error: … fe_sendauth: no password supplied
```

En 600 entra sin preguntar; en 644 psql no lee el fichero y, con `-w`, no puede pedir la contraseña.
Ninguno de los dos ficheros está en el repositorio: la plantilla sin clave es
`db/clientes/pg_service.conf.ejemplo`.

Salida real: *pendiente*

### Parada limpia (`stop_grace_period`)

```bash
docker inspect -f '{{.Config.StopTimeout}} {{.Config.StopSignal}}' mi-postgres
time docker compose stop db
docker logs --tail 5 mi-postgres
docker compose start db
```

```
60 SIGINT
real    0m1.xxxs
… LOG:  received fast shutdown request
… LOG:  database system is shut down
```

Al arrancar, en el registro **no** aparece `database system was not properly shut down`.

Salida real: *pendiente*

---

## H · Control de acceso a `bifi` (ASGBD RA3)

Todas las lanza `sudo ./db/pruebas/probar.sh` (líneas `Q1`…`Q12`). A mano, en el servidor, con las
contraseñas de `.env` cargadas (apartado «Preparación»):

```bash
como() { PGPASSWORD="$2" psql -h "$IP_AULA_SOLO" -U "$1" -d bifi -c "$3"; }   # como <usuario> <clave> <sql>
```

> **Entrar con `-h 127.0.0.1` no sirve en esta sede.** El 5432 solo está publicado en la IP del aula
> (ASGBD RA2): a `127.0.0.1:5432` del servidor no responde nadie. Se entra por `-h $IP_AULA_SOLO`, que obliga
> igual a autenticarse por red con `scram-sha-256` y el gestor ve como un equipo más del aula.
>
> **Numeración.** El enunciado que hay en el repositorio no dice qué comprueba cada Q, salvo Q12 (intentos
> fallidos en el registro). El reparto Q1–Q11 de abajo es nuestro: **hay que confirmarlo** con el enunciado.
>
> **Salidas reales: pendientes.** Debajo de cada prueba está la salida esperada; hay que pegar la real.

| Q | Qué se comprueba | Orden | Resultado esperado | Resultado real |
|---|---|---|---|---|
| Q1 | Un investigador ve su consumo, sin escribir el esquema, y solo el suyo | `como ana "$BIFI_ANA_PASSWORD" "SELECT * FROM mi_consumo"` | Filas con `usuario = ana` y nada más (BIO-0001: 1600 núcleo-horas, 16,00 €) | *pendiente* |
| Q2 | …y no lee nada más | `como ana "$BIFI_ANA_PASSWORD" "SELECT * FROM negocio.usos"` (y `negocio.uso`, `negocio.consumo`, `negocio.proyectos`) | `ERROR:  permission denied for table usos` (`… for view uso`, `… for view consumo`…) | *pendiente* |
| Q3 | Un responsable ve la factura de sus proyectos | `como marta "$BIFI_MARTA_PASSWORD" "SELECT * FROM factura"` | Solo proyectos con `responsable = marta` (BIO-0001 y las altas de prueba que tenga) | *pendiente* |
| Q4 | …y no el detalle por persona ni la factura de todos | `como marta "$BIFI_MARTA_PASSWORD" "SELECT * FROM mi_consumo"` (y `negocio.factura_proyecto`, `negocio.usos`) | `permission denied for view mi_consumo` (…) | *pendiente* |
| Q5 | Administración lo ve todo menos los hashes, da de alta y no borra | `como cesar "$BIFI_CESAR_PASSWORD" "SELECT count(*) FROM negocio.proyectos"`; `"SELECT hash FROM negocio.usuarios"`; `"BEGIN; INSERT INTO negocio.proyectos VALUES ('QQQ-0005','Prueba Q5 que se deshace','marta','academica'); ROLLBACK;"`; `"DELETE FROM negocio.proyectos WHERE false"` | Un número; `permission denied for table usuarios`; `INSERT 0 1` y `ROLLBACK`; `permission denied for table proyectos` | *pendiente* |
| Q6 | `panel` no borra usos ni toca la estructura de `negocio` | `docker exec -e PGPASSWORD="$BIFI_PANEL_PASSWORD" mi-postgres psql -h db -U panel -d bifi -c "DELETE FROM negocio.usos WHERE false"` (y `CREATE TABLE negocio.q6 (x int)`, `DROP TABLE negocio.usos`, `UPDATE negocio.proyectos …`) | `permission denied for table usos`; `permission denied for schema negocio`; `must be owner of table usos`; `permission denied for table proyectos` | *pendiente* |
| Q7 | `panel` sí crea en su esquema | Lo mismo con `-c "CREATE TABLE panel.q7 (x int); DROP TABLE panel.q7;"` | `CREATE TABLE` y `DROP TABLE` | *pendiente* |
| Q8 | `PUBLIC` sin nada | `docker compose exec -u postgres db psql -d bifi -c '\l bifi' -c '\dn+'` | Ninguna entrada que empiece por `=` (sería `PUBLIC`) | *pendiente* |
| Q9 | Dueños | `docker compose exec -u postgres db psql -d bifi -c '\dn' -c '\dt negocio.*' -c '\dv negocio.*'` | `negocio` y todas sus tablas y vistas: `bifi_dueno`; `panel`: `panel`. `\du`: `bifi_dueno` `Cannot login` | *pendiente* |
| Q10 | Ningún permiso directo a una persona | `docker compose exec -u postgres db psql -d bifi -c "SELECT grantee, table_name, privilege_type FROM information_schema.table_privileges WHERE grantee IN ('ana','luis','marta','jorge','cesar')"` | `(0 rows)` | *pendiente* |
| Q11 | Cuentas: grupos, caducidad, `search_path`; sin `resp_demo` | `\du` y `\drg` (ver `docs/db/privilegios.md`); `como ana "$BIFI_ANA_PASSWORD" "SHOW search_path"`; `como resp_demo x "SELECT 1"` | Cada persona en su grupo, `valid until 2027-06-30`; `negocio, public`; `pg_hba.conf rejects connection for host …, user "resp_demo"` (no es miembro de ningún grupo: cae en el `reject` final; `du` confirma que el rol ya no existe) | *pendiente* |
| Q12 | Los intentos fallidos quedan registrados | `como ana mala "SELECT 1"; docker compose logs --since 1m db \| grep -E 'connection received\|authentication failed'` | `FATAL:  password authentication failed for user "ana"` y `DETAIL:  Connection matched file "/etc/postgresql/pg_hba.conf" line …` en el registro | *pendiente* |

La tabla completa de quién puede qué (`has_table_privilege` para todos los roles y objetos) y la salida
comentada de `\du` y `\dp negocio.*` están en [`docs/db/privilegios.md`](db/privilegios.md).
