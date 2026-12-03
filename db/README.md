# db/ · PostgreSQL de la sede (ASGBD RA2 · «La base abre a clientes de fuera»)

Todo lo que necesita la base para nacer configurada, sin tocar nada a mano: la imagen, la configuración,
las bases, los usuarios y sus permisos. Ni las contraseñas ni los nombres de la base del panel y de sus
usuarios están escritos aquí: llegan de `.env` por variables de entorno (`compose.yaml`).

## Variables de `.env` que usa la base

| Variable | Valor en `.env.example` | Para qué |
|---|---|---|
| `DB_NAME`, `DB_USER`, `DB_PASSWORD` | (vacío) | Base de la web, su usuario y su contraseña |
| `POSTGRES_PASSWORD` | (vacío) | Contraseña del administrador `postgres` |
| `DB_IP_AULA` | (vacío) | IP del servidor en el aula, sin máscara (la de `IP_AULA` en `sede.env`). `compose.yaml` publica el 5432 **solo** ahí. `instalar.sh` para si no coincide con `sede.env`. |
| `BIFI_DB` | `bifi` | Base del panel del BIFI (la práctica pide que se llame `bifi`) |
| `BIFI_PANEL_USER`, `BIFI_PANEL_PASSWORD` | `panel`, (vacío) | Usuario con el que entra la aplicación del panel desde Compose |
| `BIFI_ANA_PASSWORD`, `BIFI_LUIS_PASSWORD`, `BIFI_MARTA_PASSWORD`, `BIFI_JORGE_PASSWORD`, `BIFI_CESAR_PASSWORD` | (vacío) | Contraseña de cada cuenta personal de `bifi` (RA3). Los nombres de las cuentas son fijos. |

El enunciado habla de `PANEL_DB_PASSWORD`, `RESP_DEMO_PASSWORD` e `IP_AULA`. En este proyecto son
`BIFI_PANEL_PASSWORD`, `BIFI_<PERSONA>_PASSWORD` y `DB_IP_AULA`: `IP_AULA` ya existe en `sede.env` con la
máscara (`192.168.6.105/24`), y Compose necesita la IP sola.

En el resto de este documento se usan los valores de `.env.example` (`bifi`, `panel`). Si
cambias los nombres en `.env`, `sudo ./instalar.sh bd` vuelve a generar `pg_hba.conf` y crea lo que falte.
`instalar.sh` comprueba que los nombres solo tienen minúsculas, números y `_`, que `BIFI_DB` es distinta
de `DB_NAME` y que ningún usuario se repite ni se llama `postgres`.

Lo que **no** sale de `.env`, a propósito:
- `postgres` (el administrador): es también el usuario del sistema dentro de la imagen, y la línea `peer`
  de `pg_hba.conf` se basa en que se llamen igual.
- `db` (el host al que se conectan la web y el panel): es el nombre del servicio en el propio `compose.yaml`.
- Las redes del aula: salen de `REDES_AULA` en `sede.env`, que es donde el proyecto guarda los datos de red.
- `responsables` (el grupo de los responsables): `pg_hba.conf` lo nombra (`+responsables`).

## Qué hay

| Fichero | Qué hace |
|---|---|
| `Dockerfile` | Imagen `postgres:16` oficial + el locale `es_ES.UTF-8` (sin él no se puede crear `bifi` con colación española). |
| `conf/postgresql.conf` | Parámetros del gestor. Se monta en `/etc/postgresql/postgresql.conf` y se arranca con `-c config_file=…`. |
| `conf/pg_hba.conf.tpl` | Plantilla de las reglas de acceso: quién entra, a qué base, desde dónde y cómo. |
| `conf/pg_hba.conf` | **Lo genera `instalar.sh`** desde la plantilla con los nombres de `.env` y las redes de `sede.env` (no va a Git). Es el que se monta; se pasa con `-c hba_file=…` en `compose.yaml` (y también está en `postgresql.conf`). |
| `init/` | Lo único que se monta en `/docker-entrypoint-initdb.d`: los scripts que la imagen ejecuta al crear el volumen. |
| `init/01_esquema.sql` | Tabla `inventario` de la web (base `DB_NAME`). |
| `init/02_datos.sql` | Sus 20 filas. |
| `init/03_usuario_web.sh` | Usuario de la web (`DB_USER`): leer, insertar y editar `inventario`, pero no borrar. |
| `init/04_bifi.sh` | Base `bifi` (UTF-8, colación ICU `es-ES`, zona `Europe/Madrid`), esquemas del panel, roles (`bifi_dueno`, los tres grupos, `panel` y las cuentas personales), tablas y vistas (de `bifi_dueno`), límites, tiempos de espera y caducidad; quita `resp_demo`; aplica `db/privilegios.sql`. Idempotente. Si encuentra una `bifi` antigua con colación libc y **vacía**, la vuelve a crear con ICU. |
| `privilegios.sql` | (ASGBD RA3) Todos los permisos de `bifi`: base, esquemas, tablas y vistas. Primero quita todo y después da lo justo, solo a grupos y al panel. Lo aplica `init/04_bifi.sh` (`compose.yaml` lo monta en `/etc/postgresql/privilegios.sql`). |
| `panel/datos-iniciales.sql` | Primera carga de las tablas del panel desde `panel/datos-ejemplo/*.json`. La lanza `instalar.sh` (fase `bd`); no está en `init/` porque necesita los JSON, que solo le llegan desde `instalar.sh`. |
| `pruebas/probar.sh` | Pruebas P1, P2, P4–P8, `pg_hba_file_rules`, puerto publicado, `.pgpass` 644/600 y qué IP ve el gestor. `sudo ./db/pruebas/probar.sh parada` añade la de `stop_grace_period`. |
| `clientes/pg_service.conf.ejemplo` | El servicio `[bifi]` para el equipo del responsable, **sin contraseña**. |
| `clientes/configurar-cliente.sh` | Crea `~/.pg_service.conf` y `~/.pgpass` (600) para `psql service=bifi` en el equipo de quien lo lanza. Admite la base y el usuario como argumentos. |

## Roles

| Rol | Tipo | Para qué | Desde dónde entra (pg_hba.conf) | Límites |
|---|---|---|---|---|
| `postgres` | superusuario | Administrador del servidor | **Solo** por socket dentro del contenedor, como usuario `postgres` del sistema (`peer`). Por red, nunca (P2). | — |
| `DB_USER` (de `.env`) | login | La web (`mi-apache`), base `DB_NAME` | Redes de Compose, con contraseña, solo a `DB_NAME` | 25 conexiones; `SELECT`, `INSERT`, `UPDATE` en `inventario`; sin `DELETE` |
| `bifi_dueno` | **sin login** | Dueño del esquema `negocio` y de todo lo que contiene (S1) | Nadie entra con él | — |
| `BIFI_PANEL_USER` (`panel`) | login (servicio, no caduca) | La aplicación del panel (P1). Dueño del esquema `panel` | Redes de Compose, con contraseña, solo a `bifi` | 10 conexiones, consultas de 5 s, transacción parada 15 s |
| `investigadores` | grupo, sin login | Ven su consumo | `+investigadores`: sus miembros, desde el aula | — |
| `responsables` | grupo, sin login | Ven la factura de sus proyectos | `+responsables`: sus miembros, desde el aula | — |
| `administracion` | grupo, sin login | Ve todo `negocio` y da de alta proyectos | `+administracion`: sus miembros, desde el aula | — |
| `ana`, `luis` | login, miembros de `investigadores` | Cuentas personales | Aula, con contraseña | 2 conexiones, 5 s, 60 s parada, caducan el `2027-06-30`, `search_path = negocio, public` |
| `marta`, `jorge` | login, miembros de `responsables` | Cuentas personales | Aula, con contraseña | ídem |
| `cesar` | login, miembro de `administracion` | Cuenta personal | Aula, con contraseña | ídem |

Notas:
- Ninguno es superusuario ni puede crear bases ni roles (`NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION
  NOBYPASSRLS`).
- Las cuentas personales se llaman como los usuarios del panel (`panel/datos-ejemplo/usuarios.json`) porque
  las vistas `mi_consumo` y `factura` comparan esa columna con `current_user`. Sus contraseñas **no** son las
  del panel web: las de `psql` salen de `.env` (`BIFI_<PERSONA>_PASSWORD`); las del panel, del hash de
  `negocio.usuarios`.
- `resp_demo` (el usuario de pruebas de RA2) ya no existe: `04_bifi.sh` hace `REASSIGN OWNED` y
  `DROP OWNED` en `bifi` y en la base de la web, y después `DROP ROLE`. Las pruebas de RA2 que lo usaban
  (P3, P5, P6, P8) se hacen ahora con `marta`.
- Para dar acceso a otra persona no hay que tocar `pg_hba.conf` ni los permisos: se crea su cuenta en
  `04_bifi.sh` (con su contraseña en `.env`) y se mete en su grupo (`GRANT investigadores TO …`).
- Los límites y ajustes de rol (`CONNECTION LIMIT`, `statement_timeout`, `search_path`) son de cada cuenta:
  **no se heredan del grupo**. Por eso se fijan en cada una.
- Por defecto PostgreSQL deja conectar a cualquier rol a cualquier base (`PUBLIC` tiene `CONNECT`);
  `db/privilegios.sql` lo quita. `pg_hba.conf` y los permisos se complementan: aunque una línea de
  `pg_hba.conf` deje pasar a alguien, si no tiene `CONNECT` sobre la base, no entra.

## Control de acceso a `bifi` (ASGBD RA3)

Todo está en dos ficheros y se aplica en cada `sudo ./instalar.sh` (S10): `db/init/04_bifi.sh` crea roles,
esquemas, tablas y vistas; `db/privilegios.sql` reparte los permisos, primero quitándolo todo y después
dando lo justo. No hay nada que hacer a mano en `psql`.

### Esquemas y objetos

| Objeto | Dueño | Qué es |
|---|---|---|
| esquema `negocio` | `bifi_dueno` | Los datos |
| `negocio.usuarios` | `bifi_dueno` | `usuario` (PK), `nombre`, `perfil` (`investigador`, `responsable`, `cesar`), `hash` (bcrypt del panel) |
| `negocio.proyectos` | `bifi_dueno` | `codigo` (PK, `AAA-0000`), `titulo` (5–120), `responsable` → `usuarios`, `tarifa` (`academica`, `empresa`) |
| `negocio.miembros` | `bifi_dueno` | `proyecto` → `proyectos`, `usuario` → `usuarios` (PK de las dos) |
| `negocio.usos` | `bifi_dueno` | `id`, `proyecto`, `usuario`, `maquina`, `nucleos` (> 0), `horas` (> 0), `fecha` |
| `negocio.consumo` (vista) | `bifi_dueno` | `proyecto`, `usuario`, `nucleo_horas`, `importe`: `nucleos * horas` y el importe según la tarifa. **Sin filtrar** (para el panel). |
| `negocio.factura_proyecto` (vista) | `bifi_dueno` | `proyecto`, `responsable`, `nucleo_horas`, `importe`, por proyecto. **Sin filtrar** (para el panel). |
| `negocio.mi_consumo` (vista) | `bifi_dueno` | `negocio.consumo` `WHERE usuario = current_user` (para `investigadores`) |
| `negocio.factura` (vista) | `bifi_dueno` | `negocio.factura_proyecto` `WHERE responsable = current_user` (para `responsables`) |
| `negocio.uso` (vista, sinónimo) | `bifi_dueno` | La tabla `negocio.usos` tal cual, con el nombre del enunciado |
| esquema `panel` | `panel` | Lo propio de la aplicación |
| `panel.acceso` | `panel` | Auditoría de los logins del panel (la crea el propio panel) |

**Por qué el filtro de `mi_consumo` y `factura` es seguro.** Dentro de una vista, `current_user` es quien
hace la consulta, no el dueño de la vista. La vista lee las tablas con los permisos de su dueño
(`bifi_dueno`), así que la persona no necesita, ni tiene, permiso sobre las tablas: solo sobre la vista, y
esta solo le devuelve sus filas. Las dos llevan `security_barrier`: el `WHERE usuario = current_user` se
aplica antes que cualquier condición que añada quien consulta.

**Sinónimo (S7).** PostgreSQL no tiene `CREATE SYNONYM`; una vista que devuelve otra tabla tal cual hace lo
mismo. El enunciado llama `uso` a la tabla de consumos y aquí se llama `usos` desde antes (la usan el panel
y la carga de datos). `negocio.uso` permite usar el nombre del enunciado sin renombrar la tabla ni tocar el
panel. Como es una vista simple, también admitiría `INSERT`/`UPDATE`/`DELETE`, pero solo a quien tuviera ese
permiso sobre la vista (nadie lo tiene).

**`search_path` (S7).** Cada cuenta personal tiene `search_path = negocio, public`: `ana` escribe
`SELECT * FROM mi_consumo` y `marta`, `SELECT * FROM factura`, sin `negocio.` delante. No les da ningún
permiso: solo cambia dónde se buscan los nombres.

### Quién puede qué (`db/privilegios.sql`)

| | `CONNECT` bifi | `USAGE` negocio | Objetos de `negocio` | Esquema `panel` |
|---|---|---|---|---|
| `PUBLIC` | — | — | — | — |
| `investigadores` | sí | sí | `SELECT` en `mi_consumo` | — |
| `responsables` | sí | sí | `SELECT` en `factura` | — |
| `administracion` | sí | sí | `SELECT` en `proyectos`, `miembros`, `usos`, `uso`, `consumo`, `factura_proyecto`; `SELECT (usuario, nombre, perfil)` en `usuarios` (sin `hash`); `INSERT` en `proyectos` y `miembros` | — |
| `panel` | sí | sí | `SELECT` en `usuarios`, `usos`, `consumo`, `factura_proyecto`; `SELECT, INSERT` en `proyectos`; `SELECT, INSERT, DELETE` en `miembros` | dueño |
| `ana` … `cesar` | por su grupo | por su grupo | por su grupo (ningún `GRANT` directo, S3) | — |

Nadie más que `bifi_dueno` tiene `CREATE` en `negocio`, y nadie tiene `UPDATE` en ninguna tabla. `PUBLIC` no
tiene nada en `public`, `negocio` ni `panel`. La salida comentada de `\du`, `\dp negocio.*` y la tabla de
`has_table_privilege` están en [`docs/db/privilegios.md`](../docs/db/privilegios.md); la lista de
comprobación de seguridad, en [`docs/db/seguridad.md`](../docs/db/seguridad.md).

### Pantallas del panel → sentencias → privilegio mínimo de `panel` (S4)

| Pantalla | Sentencias (funciones de `panel/comun/`) | Qué necesita `panel` |
|---|---|---|
| `login.php` | `SELECT usuario, nombre, perfil, hash FROM negocio.usuarios` (`entrar()`); `CREATE TABLE IF NOT EXISTS panel.acceso` + `INSERT INTO panel.acceso` (`registrar_acceso()`) | `SELECT` en `usuarios`; dueño del esquema `panel` |
| `index.php` | `SELECT … FROM negocio.usuarios, proyectos, miembros` + `LEFT JOIN negocio.consumo` (`proyectos_visibles()`) | `SELECT` en `usuarios`, `proyectos`, `miembros`, `consumo` |
| `proyecto.php` (ver) | `proyecto_visible()` (+ `negocio.factura_proyecto`), `miembros_de()`, `consumo_de()` (`negocio.consumo`), `consumo_por_maquina()` (`negocio.usos`), `usuarios_con_perfil()` | `SELECT` en `usuarios`, `proyectos`, `miembros`, `usos`, `consumo`, `factura_proyecto` |
| `proyecto.php` (añadir/quitar miembro) | `INSERT INTO negocio.miembros … SELECT … FROM proyectos, usuarios`; `DELETE FROM negocio.miembros USING proyectos, usuarios` (`gestionar_miembros()`) | `INSERT`, `DELETE` en `miembros`; `SELECT` en `proyectos`, `usuarios` |
| `proyecto-nuevo.php` | `SELECT` de `usuarios` y `proyectos` (`validar_proyecto()`); `INSERT INTO negocio.proyectos` + `INSERT INTO negocio.miembros … SELECT FROM usuarios` (`crear_proyecto()`) | `INSERT` en `proyectos` y `miembros` |
| `estado-bd.php` | `pg_database`, `pg_roles`, `current_setting()` (`estado_bifi()`) | nada: son del catálogo |

Ninguna pantalla hace `UPDATE`, ni `DELETE` fuera de `miembros`, ni toca `usos` más que para leer: por eso
`panel` no tiene esos permisos. Si alguien consiguiera sus credenciales, no podría cambiar contraseñas,
inventarse consumos, borrar el historial de uso ni cambiar la estructura de las tablas.

Para verlo: `docker compose exec -u postgres db psql -d bifi -c '\dp negocio.*'`.
**Primera carga.** En cada instalación, después de `04_bifi.sh`, `instalar.sh` pasa el contenido de
`panel/datos-ejemplo/*.json` a `panel/datos-iniciales.sql` como variables de `psql`, y lo ejecuta como
`postgres` por el socket. El script:
1. solo carga si `usuarios` está vacía (si no, volverían los miembros que alguien haya quitado desde el panel);
2. convierte los JSON en filas con `jsonb_to_recordset`, todo en una transacción;
3. antes del `COMMIT` comprueba que cada registro de los JSON está en la base; si falta alguno, `ROLLBACK`
   y la instalación se para.

El panel no vuelve a leer esos JSON (ni siquiera están dentro de su imagen). Detalle en
[`panel/readme.md`](../panel/readme.md#dónde-están-los-datos).

## P7 · Codificación, colación ICU, zona horaria y PUBLIC

- **`ENCODING UTF8`**: guarda cualquier carácter (ñ, tildes, €).
- **`LOCALE_PROVIDER icu` + `ICU_LOCALE 'es-ES'`**: la ordenación (`ORDER BY`, índices de texto) la hace la
  librería ICU con las reglas del español: `Ávila, nube, ñu, oso` (con colación `C` saldría `nube, oso,
  Ávila, ñu`). Con ICU el resultado no depende de la versión de la libc del contenedor; con libc, una
  actualización de la imagen podría cambiar el orden y dejar índices mal ordenados. `LC_COLLATE` y
  `LC_CTYPE` (`es_ES.UTF-8`, de `db/Dockerfile`) siguen siendo obligatorios para lo que ICU no cubre.
- **La colación no se puede cambiar en una base ya creada**: por eso se parte de `template0` y, si
  `04_bifi.sh` encuentra una `bifi` antigua con libc, solo la recrea si está vacía. Con datos: copia
  (`pg_dump`), `DROP DATABASE bifi`, `sudo ./instalar.sh bd` y restaurar.
- **`timezone = 'Europe/Madrid'`**: en `postgresql.conf` (todo el servidor) y además en la propia base
  (`ALTER DATABASE bifi SET timezone`), que es lo que se ve con `\drds`.
- **PUBLIC sin privilegios**: por defecto toda base da a `PUBLIC` `Tc` (`T` = crear tablas temporales,
  `c` = conectar). `REVOKE ALL ON DATABASE bifi FROM PUBLIC` lo quita; en `psql -l` ya no aparece
  `=Tc/postgres` y solo quedan `panel=c`, `investigadores=c`, `responsables=c` y `administracion=c`. `CREATE` en el esquema `public` ya no lo tiene
  `PUBLIC` desde PostgreSQL 15.

## Cuándo se ejecuta cada cosa

1. **Primer arranque (volumen vacío).** La imagen crea el clúster, el administrador y la base `DB_NAME`, y
   ejecuta por orden alfabético los `.sql` y `.sh` de `db/init/`: `01` → `02` → `03` → `04`. Solo se
   monta esa carpeta, así que nada más de `db/` (configuración, pruebas, cliente) puede ejecutarse por
   error. Para que vuelva a ejecutarse hay que partir de un volumen vacío (ver
   [Volver a empezar](#volver-a-empezar-desde-cero)).
2. **Arranques siguientes.** Ya hay datos: no se ejecuta nada de lo anterior.
3. **Cada `sudo ./instalar.sh`** (fase `web`, o sola con `sudo ./instalar.sh bd`) repite `04_bifi.sh`:

       docker exec -u postgres mi-postgres bash /docker-entrypoint-initdb.d/04_bifi.sh

   Crea lo que falte (también las tablas del panel) y vuelve a fijar contraseñas, límites y permisos. Si
   cambias una contraseña de `bifi` en `.env`, se aplica así. Después carga los datos del panel si la base
   aún no los tiene (`panel/datos-iniciales.sql`), instala `psql` en el servidor y prepara
   `psql service=bifi` (ver P8).

## postgresql.conf, parámetro a parámetro

Lo que no está en el fichero toma el valor por defecto de PostgreSQL 16. La columna «Para aplicarlo» dice
qué hace falta después de cambiarlo: **reload** = `docker compose exec -u postgres db psql -c "SELECT
pg_reload_conf()"` (sin cortar a nadie); **restart** = `docker compose restart db` (corta las conexiones).
Para cada parámetro lo dice también `SELECT name, context FROM pg_settings` (`postmaster` = restart;
`sighup`, `user` o `superuser-backend` = reload).

| Parámetro | Valor | Para aplicarlo | Por qué |
|---|---|---|---|
| `listen_addresses` | `'*'` | restart | Escucha en todas las interfaces **del contenedor**: red frontal, red trasera y loopback. Con `localhost` solo atendería dentro del contenedor y ni la web ni el panel podrían entrar. Quién entra lo decide `pg_hba.conf`, y desde fuera del servidor solo se llega por la IP del aula (`compose.yaml`). |
| `port` | `5432` | restart | El puerto estándar. `compose.yaml` lo publica **solo** en `DB_IP_AULA:5432`. |
| `hba_file` | `/etc/postgresql/pg_hba.conf` | restart | Así el `pg_hba.conf` que se usa es el de `db/conf/` y no el que `initdb` deja dentro del volumen. Va también en el `command:` de `compose.yaml` (`-c hba_file=…`). |
| `max_connections` | `60` | restart | (P5) Conexiones de todo el servidor, sumando los límites por usuario: web 25 + panel 10 + 5 cuentas personales × 2 + 3 reservadas = 48, y 12 de margen para personas que se añadan a los grupos o una herramienta de copia. El defecto (100) reserva memoria para conexiones que nunca llegan. |
| `superuser_reserved_connections` | `3` | restart | De esas 60, 3 quedan siempre para el administrador: si una aplicación agota las conexiones, `postgres` aún puede entrar a ver qué pasa. |
| `password_encryption` | `'scram-sha-256'` | reload | Cómo se guardan las contraseñas **a partir de ahora** (las ya guardadas no cambian hasta que se vuelven a fijar; `04_bifi.sh` las fija en cada instalación). Es el defecto en la 16; se deja escrito porque `pg_hba.conf` pide `scram-sha-256` y una contraseña en `md5` no valdría. |
| `idle_in_transaction_session_timeout` | `'10min'` | reload | (P6) Una sesión con una transacción abierta y parada retiene bloqueos e impide limpiar filas viejas. 10 min para todo el servidor no corta al administrador; `panel` (15 s) y las cuentas personales (60 s) tienen un valor más corto en `04_bifi.sh`. |
| `log_connections` | `on` | reload (sesiones nuevas) | Cada conexión deja en el registro **desde qué IP** llega y qué línea de `pg_hba.conf` la autorizó. Es lo que demuestra qué IP ve el gestor. |
| `log_disconnections` | `on` | reload (sesiones nuevas) | Cada desconexión, con la duración de la sesión. |
| `log_line_prefix` | `'%m [%p] %q%u@%d '` | reload | Delante de cada línea: fecha con milisegundos, número de proceso y `usuario@base`. |
| `log_timezone`, `timezone` | `'Europe/Madrid'` | reload | Sin esto la imagen usa UTC y las horas del registro y de `now()` no cuadran con las del aula. |

`pg_hba.conf` se aplica con **reload** (es lo que hace `sudo ./instalar.sh bd`).

Los otros límites van **por usuario**, en `04_bifi.sh` (se aplican en la siguiente conexión de ese usuario):

| Orden | Para qué |
|---|---|
| `ALTER ROLE … CONNECTION LIMIT 25` / `10` / `2` | (P5) Conexiones simultáneas de la web, `panel` y cada cuenta personal. La siguiente da `too many connections for role`. |
| `ALTER ROLE … SET statement_timeout = '5s'` | (P6) Una consulta de `panel` o de una cuenta personal que pase de 5 s se cancela (`canceling statement due to statement timeout`; se prueba con `SELECT pg_sleep(6)`). No va en `postgresql.conf` porque afectaría también al administrador (copias, mantenimiento); la documentación de PostgreSQL desaconseja ponerlo para todos. |
| `ALTER ROLE … SET idle_in_transaction_session_timeout = '15s'` / `'60s'` | (P6) El panel abre y cierra cada transacción en la misma petición: 15 s parado ya es un fallo. Un responsable con `psql` puede estar pensando: 60 s. |

Para ver los valores en marcha:

    docker exec -u postgres mi-postgres psql -c "SELECT name, setting FROM pg_settings WHERE source = 'configuration file'"
    docker exec -u postgres mi-postgres psql -c "SELECT rolname, rolconnlimit, rolconfig FROM pg_roles WHERE rolname IN ('panel','ana','marta','cesar')"

## pg_hba.conf, línea a línea

PostgreSQL lee de arriba abajo y aplica **la primera línea que coincide** (tipo de conexión, base, usuario y
dirección); no sigue mirando. Si la primera que coincide es `reject`, la conexión se corta aunque la
contraseña sea buena. Si no coincide ninguna, también se rechaza; la última línea lo deja escrito.

El fichero que usa PostgreSQL (`db/conf/pg_hba.conf`) lo genera `instalar.sh` desde `db/conf/pg_hba.conf.tpl`:
pone los nombres de `.env` en las líneas 4 y 5, y escribe la línea 6 una vez por cada red de `REDES_AULA`.
Antes de instalarlo comprueba que están las líneas del grupo y de la web, y que la última es el `reject`.
Para verlo tal como lo ha leído el gestor (incluida la columna `error`, que debe estar vacía):

    docker compose exec -u postgres db psql -c "SELECT line_number, type, database, user_name, address, auth_method, error FROM pg_hba_file_rules"

Tres palabras que aparecen en el fichero:
- `samenet`: cualquier dirección de las redes a las que está conectado el contenedor, es decir, las dos
  redes de Compose (`frontal` y `trasera`). No hace falta escribir sus rangos (Docker los elige al crear
  las redes); se ven con `docker network inspect`.
- `+responsables`: cualquier usuario que sea miembro del rol de grupo `responsables`.
- `all`: cualquier IP, IPv4 o IPv6.

Por red solo se permite `scram-sha-256`; no hay ninguna línea `trust`, `password` ni `md5`. La regla que
trae la imagen por defecto (`host all all all scram-sha-256`) no existe: este fichero la sustituye entero.

| # | Línea | Quién y desde dónde | Qué pasa |
|---|---|---|---|
| 1 | `local all postgres peer` | El administrador por el socket, dentro del contenedor | Entra si el usuario del sistema también es `postgres` (`docker compose exec -u postgres db psql`). Así entran los scripts de `db/init/` al iniciar. Como `root` dentro del contenedor: `Peer authentication failed`. |
| 2 | `local all all scram-sha-256` | Cualquier otro usuario por el socket | Con contraseña. Es lo que usa `instalar.sh verificar` para probar que la web no puede borrar. |
| 3 | `host all postgres all reject` | **P2.** El administrador por red, desde cualquier IP | Rechazado siempre, venga de Compose, del aula o del propio servidor. Va la primera de las `host` para que ninguna de las siguientes le sirva. |
| 4 | `host bifi panel samenet scram-sha-256` | **P1.** El usuario `panel` a la base `bifi`, desde Compose | Entra con contraseña. A otra base, o desde el aula, no coincide y cae en la 7. |
| 5 | `host <DB_NAME> <DB_USER> samenet scram-sha-256` | La web existente a su base, desde Compose | Entra con contraseña. Es la única excepción a «por red solo `bifi`»: sin ella la web dejaría de funcionar. |
| 6 | `host bifi +investigadores 192.168.6.0/24 scram-sha-256`, lo mismo con `+responsables` y `+administracion`, y cada una también para `192.168.8.0/24` y `192.168.2.0/24` (9 líneas) | **P3 / RA3.** Las cuentas personales (miembros de uno de los tres grupos) a `bifi`, desde el aula | Entra con contraseña. Qué puede ver cada uno lo deciden los privilegios, no esta línea. Si cambian las redes, se cambian en `REDES_AULA` (`sede.env`) y `sudo ./instalar.sh bd` regenera el fichero. |
| 7 | `host all all all reject` | **P4.** Todo lo demás | Rechazado: `panel` o la web desde el aula, una persona a otra base o desde fuera del aula, cualquier usuario inventado… |

Para cambiar las reglas se edita la **plantilla** (`pg_hba.conf.tpl`), no el fichero generado, y se lanza
`sudo ./instalar.sh bd`: lo regenera y hace que PostgreSQL lo vuelva a leer (`pg_reload_conf()`, sin
reiniciar). Para `postgresql.conf`, después de editarlo:

    docker exec -u postgres mi-postgres psql -c "SELECT pg_reload_conf()"

Los dos ficheros se montan uno a uno. `instalar.sh` escribe encima del mismo fichero, así que el contenedor
ve el cambio. Algunos editores, en cambio, guardan creando un fichero nuevo y el contenedor sigue viendo el
antiguo. Si tras recargar no cambia nada: `docker exec mi-postgres cat /etc/postgresql/pg_hba.conf` para
comprobarlo, y `docker compose up -d --force-recreate db` para que lo vuelva a montar.

El registro dice qué línea autorizó cada conexión, por ejemplo
`connection authenticated: identity="marta" method=scram-sha-256 (/etc/postgresql/pg_hba.conf:35)`.

## Qué IP ve el gestor

PostgreSQL decide con la IP **de origen** que le llega. Esa IP depende de por dónde viaja la conexión. Se
ve en el propio gestor con `SELECT inet_client_addr()` y en el registro (`connection received: host=…`).
`db/pruebas/probar.sh` la mide en las tres situaciones.

| Desde dónde | IP que ve el gestor | Por qué | Línea de pg_hba.conf |
|---|---|---|---|
| **Compose** (el panel, la web) | La IP del contenedor en la red compartida, p. ej. `172.19.0.4` | Los contenedores hablan directamente por la red de Docker: no hay NAT. Como `db` está en `frontal` y en `trasera`, el DNS de Docker puede devolver la IP de cualquiera de las dos; las dos son `samenet`. | 4 o 5 |
| **Otro equipo del aula** | La IP real de ese equipo, p. ej. `192.168.6.50` | El puerto publicado (`192.168.6.105:5432:5432`) funciona con una regla DNAT de iptables: cambia el **destino** (de `192.168.6.105:5432` a la IP del contenedor) pero no el **origen**. | 6 o 7 |
| **El propio servidor, a su IP del aula** (`psql -h 192.168.6.105`) | `192.168.6.105`, la IP del servidor en el aula | Es una conexión que sale del servidor hacia su propia IP: Docker le aplica el mismo DNAT y el origen sigue siendo `192.168.6.105`. Para el gestor es un equipo más del aula. | 6 o 7 |
| **El propio servidor, a `127.0.0.1`** (`psql -h localhost`) | Ninguna: `Connection refused` | El 5432 solo está publicado en la IP del aula, no en el loopback. (Si se publicara en todas las interfaces, `docker-proxy` atendería `127.0.0.1` y el gestor vería la puerta de enlace de la red de Compose, p. ej. `172.18.0.1`, que es `samenet`: la conexión parecería venir de Compose.) | — |
| **Dentro del propio contenedor** (`docker compose exec db psql`) | Socket: ninguna IP (`inet_client_addr()` da vacío). Con `-h 127.0.0.1`: `127.0.0.1` | No sale del contenedor. | 1 o 2 (socket); con `-h`, 4 o 5 (`127.0.0.1` es `samenet`) |

Por eso se publica solo en la IP del aula: con `5432:5432` (todas las interfaces), una conexión a
`localhost` desde el servidor llegaría con una IP de Compose y le servirían las líneas pensadas para los
contenedores. Las IPs de ejemplo (`172.18…`, `172.19…`) son las que Docker suele dar en una VM limpia; las
reales de vuestra VM las imprime `db/pruebas/probar.sh`. Las filas 2 y 3 describen Docker con su
configuración por defecto (iptables y `userland-proxy` activados).

## P8 · `psql service=bifi` con `.pgpass`

En vez de escribir servidor, puerto, base, usuario y contraseña cada vez:

- `~/.pg_service.conf` define el servicio `bifi` (sin contraseña):

      [bifi]
      host=192.168.6.105
      port=5432
      dbname=bifi
      user=marta

- `~/.pgpass` guarda la contraseña, una línea por conexión: `servidor:puerto:base:usuario:contraseña`
  (en la contraseña, `:` y `\` se escriben `\:` y `\\`). **psql lo ignora si los permisos no son `600`**
  (`WARNING: password file … has group or world access`).

Los dos ficheros están en la carpeta personal de cada usuario, **fuera del repositorio** (`.gitignore`
además los excluye por si alguien los copia dentro). En el repositorio solo está la plantilla sin clave,
`db/clientes/pg_service.conf.ejemplo`. Los crea `db/clientes/configurar-cliente.sh`:

- En el servidor, `instalar.sh` lo ejecuta para quien lanzó `sudo`, con `BIFI_DB`, la cuenta `marta` y la
  contraseña de `.env`.
- En el equipo del responsable (Linux): `bash configurar-cliente.sh 192.168.6.105` (o
  `bash configurar-cliente.sh 192.168.6.105 bifi <su cuenta>`: ana, luis, jorge, cesar…) y
  escribe la contraseña. El servicio se llama igual que la base.
- En Windows los ficheros son `%APPDATA%\postgresql\pgpass.conf` y `%APPDATA%\postgresql\.pg_service.conf`,
  con el mismo contenido.

Luego: `psql service=bifi` entra sin preguntar nada.

## `stop_grace_period`: decidido y probado

Al parar un contenedor (`docker compose stop`, `down`, reinicio de la VM), Docker manda la señal de parada
y espera `stop_grace_period`; si el proceso no ha terminado, lo mata con `SIGKILL`.

- Las tres señales que entiende PostgreSQL: `SIGTERM` = parada **inteligente** (*smart*: espera a que
  se desconecten todas las sesiones, y una sesión abierta la retrasaría sin fin); `SIGINT` = parada
  **rápida** (*fast*); `SIGQUIT` = inmediata (sin checkpoint, como un corte). Docker manda `SIGTERM` por
  defecto, pero la imagen oficial declara `STOPSIGNAL SIGINT`: lo que llega es la parada rápida.
- Parada rápida: PostgreSQL corta las sesiones, deshace las transacciones a medias, escribe a disco lo
  pendiente (checkpoint) y termina limpio.
- Si le llega `SIGKILL` a mitad, no pierde lo confirmado (está en el WAL), pero el siguiente arranque tiene
  que hacer **recuperación**: tarda más y en el registro aparece `database system was not properly shut
  down; automatic recovery in progress`.
- El valor por defecto de Docker son **10 s**. Con una VM lenta y el checkpoint pendiente de hasta 128 MB
  (`shared_buffers` por defecto) puede no bastar.

**Decisión: `stop_grace_period: 60s`** en el servicio `db`. En condiciones normales la parada tarda menos de
un segundo, así que no retrasa nada; los 60 s solo se esperan si de verdad hacen falta. Los demás servicios
no guardan datos a medio escribir y se quedan con los 10 s por defecto.

Para que sirva, nadie debe parar la base con `docker rm -f` o `docker kill` (mandan `SIGKILL` sin esperar).
Por eso `instalar.sh` hace `docker stop` (que respeta los 60 s) antes de borrar contenedores antiguos.

**Prueba** (`sudo ./db/pruebas/probar.sh parada`, o a mano):

```bash
docker inspect -f '{{.Config.StopTimeout}} {{.Config.StopSignal}}' mi-postgres   # 60 SIGINT
time docker compose stop db
docker logs --tail 8 mi-postgres          # received fast shutdown request … database system is shut down
docker compose start db
docker logs --tail 8 mi-postgres          # database system was shut down at …   (arranque limpio)
```

Contraprueba (lo que se evita): `docker kill mi-postgres && docker compose start db` → en el registro
`database system was interrupted` y `database system was not properly shut down; automatic recovery in
progress`.

## Pruebas

`sudo ./db/pruebas/probar.sh` hace todo lo de esta tabla menos P3 (que necesita otro equipo), y además las
pruebas Q1–Q12 de RA3 (control de acceso; órdenes y resultados en `docs/comprobaciones.md`, apartado H). `sudo ./instalar.sh
verificar` también lo lanza.

| Prueba | Orden | Resultado esperado |
|---|---|---|
| Config. de `db/conf/` | `docker exec -u postgres mi-postgres psql -c "SHOW config_file" -c "SHOW hba_file"` | `/etc/postgresql/postgresql.conf` y `/etc/postgresql/pg_hba.conf` |
| La web sigue | `curl -s -H "Host: www.huesca.empresa.lan" http://localhost/estado.php` | `ESTADO: OK` y `Filas en inventario: 20` |
| P1 | `docker exec panel php /var/www/panel/pruebas/estado-bifi.php` (o «Estado de la base» en el panel, como `cesar`) | `usuario: panel`, `base: bifi` |
| Tablas del panel | `docker exec -e PGPASSWORD=… mi-postgres psql -h db -U panel -d bifi -c "DELETE FROM negocio.proyectos WHERE false"` (y `UPDATE negocio.usuarios…`, `CREATE TABLE negocio.…`, `DROP TABLE negocio.…`) | `permission denied` / `must be owner`; `SELECT` sí funciona |
| P2 | `docker exec -e PGPASSWORD=… mi-postgres psql -h db -U postgres` | `pg_hba.conf rejects connection for host …, user "postgres"` |
| P3 | Desde **otro equipo del aula**: `psql -h 192.168.6.105 -U marta -d bifi -c "SELECT current_user, inet_client_addr()"` | `marta` y la IP de ese equipo |
| P4 | Desde ese mismo equipo: `psql -h 192.168.6.105 -U panel -d bifi` y `-U marta -d <DB_NAME>` | `pg_hba.conf rejects connection` |
| P5 | Tres `psql service=bifi` a la vez (dos con `SELECT pg_sleep(4)`) | La tercera: `too many connections for role "marta"` |
| P6 | `psql service=bifi -c "SELECT pg_sleep(6)"` | `canceling statement due to statement timeout` |
| P7 | `docker exec -u postgres mi-postgres psql -l` | `bifi \| postgres \| UTF8 \| icu \| es_ES.UTF-8 \| es_ES.UTF-8 \| es-ES \|` y en «Access privileges» **ninguna** entrada `=Tc/postgres` (PUBLIC sin nada) |
| P7 (zona) | `docker exec -u postgres mi-postgres psql -d bifi -c "SHOW timezone"` | `Europe/Madrid` (también `\drds`: `timezone=Europe/Madrid` en `bifi`) |
| P7 (orden) | `docker exec -u postgres mi-postgres psql -d bifi -c "SELECT x FROM (VALUES ('oso'),('ñu'),('nube'),('Ávila')) t(x) ORDER BY x"` | `Ávila, nube, ñu, oso` (con colación `C` saldría `nube, oso, Ávila, ñu`) |
| P8 | `ls -l ~/.pgpass` y `psql service=bifi -c "SELECT current_user"` | `-rw-------` y `marta` sin pedir contraseña |
| P8 (644) | `chmod 644 ~/.pgpass; psql service=bifi -w -c "SELECT 1"; chmod 600 ~/.pgpass` | `WARNING: password file … has group or world access` y `fe_sendauth: no password supplied` |
| `pg_hba.conf` | `docker compose exec -u postgres db psql -c "SELECT line_number, database, user_name, address, auth_method, error FROM pg_hba_file_rules"` | 7 tipos de línea, columna `error` vacía, la última `all all all reject` |
| Puerto | `docker port mi-postgres` y `psql -h 127.0.0.1 -U marta -d bifi` desde el servidor | `5432/tcp -> 192.168.6.105:5432` (nada en `0.0.0.0`) y `Connection refused` |
| P6 (panel) | `docker exec -e PGPASSWORD=… mi-postgres psql -h db -U panel -d bifi -c "SELECT pg_sleep(6)"` | `canceling statement due to statement timeout` |

Comprobaciones de la web (siguen igual):

    docker exec -u postgres mi-postgres psql -d "$DB_NAME" -c "SELECT COUNT(*) FROM inventario"          # 20
    docker exec -e PGPASSWORD="$DB_PASSWORD" mi-postgres psql -U "$DB_USER" -d "$DB_NAME" \
        -c "DELETE FROM inventario WHERE id = 1"                                                     # permission denied

## Volver a empezar desde cero

`01`, `02` y `03` no se repiten si el volumen ya existe. Para recrear todo (borra los datos; vuelven las 20
filas del inventario, los usuarios y `bifi` con los datos de ejemplo del panel):

    sudo ./instalar.sh reiniciar bd --si

Para volver a los datos de ejemplo solo en el panel, sin tocar la web: [`panel/readme.md`](../panel/readme.md#mantenimiento).

No uses `docker compose down -v`: borraría también los datos de LDAP.
