# bifi · Lista de comprobación de seguridad (ASGBD RA3 · S9)

> **Origen de la lista.** El enunciado pide aplicar «la lista de comprobación del apartado 8 de teoría».
> Ese documento (`ASGBD/ra3-teoria.md`) no está en este repositorio, así que esta lista **no es copia** de
> él: recoge los puntos habituales de seguridad de un servidor PostgreSQL. **Hay que contrastarla** con el
> apartado 8 y añadir lo que falte.

Estado: **Sí** = hecho y comprobado por una prueba; **Parcial** = hecho en parte; **No** = pendiente.

| # | Comprobación | Estado en `bifi` | Dónde / cómo se comprueba |
|---|---|---|---|
| 1 | El superusuario no entra por red | Sí | `pg_hba.conf` línea 3 (`host all postgres all reject`); P2 |
| 2 | Contraseñas con `scram-sha-256`; ninguna línea `trust`, `password` ni `md5` | Sí | `password_encryption`, `pg_hba.conf`; `db/pruebas/probar.sh` (apartado `pg_hba_file_rules`) |
| 3 | `pg_hba.conf` con lo justo y un `reject` al final | Sí | Solo `bifi` (y la base de la web desde Compose); por grupos y redes del aula; P4 |
| 4 | El puerto no está abierto donde no hace falta | Sí | Publicado solo en la IP del aula (`DB_IP_AULA`), no en `0.0.0.0` ni en `127.0.0.1` |
| 5 | Cada persona con su cuenta; ninguna cuenta compartida | Sí | `ana`…`cesar`; `resp_demo` (compartida, de pruebas) eliminada; Q11 |
| 6 | Las cuentas caducan | Sí | `VALID UNTIL '2027-06-30'` en las personales; `panel` no (es un servicio); Q11 |
| 7 | Permisos a grupos, nunca a personas (RBAC) | Sí | `db/privilegios.sql`; Q10 |
| 8 | Mínimo privilegio para cada perfil | Sí | Investigadores: su consumo; responsables: su factura; administración: lectura (sin hashes) y altas; Q1–Q5 |
| 9 | La aplicación no es dueña de los datos | Sí | `bifi_dueno` (sin login) es el dueño de `negocio`; `panel` sin DDL ni `UPDATE`, ni `DELETE` en `usos`; Q6, Q9 |
| 10 | `PUBLIC` sin privilegios | Sí | Sin `CONNECT` ni `TEMPORARY` en `bifi`; sin nada en `public`, `negocio` ni `panel`; Q8 |
| 11 | Seguridad por filas | Sí (con vistas) | `mi_consumo` y `factura` filtran por `current_user`, con `security_barrier`. No se usa RLS (`CREATE POLICY`): las vistas bastan para leer, y nadie escribe en esas tablas salvo `panel` y `administracion` |
| 12 | Límites de recursos por cuenta | Sí | `CONNECTION LIMIT`, `statement_timeout = 5s`, `idle_in_transaction_session_timeout`, `max_connections`; P5, P6 |
| 13 | Registro de conexiones y de intentos fallidos | Sí | `log_connections`, `log_disconnections`; `docker compose logs db`; Q12 |
| 14 | Credenciales fuera del repositorio | Sí | `.env` (ignorado), `.env.example` con claves vacías; `.pgpass` solo en `$HOME` con 600; P8 |
| 15 | Configuración repetible, sin pasos a mano | Sí | `db/init/04_bifi.sh` + `db/privilegios.sql` en cada `sudo ./instalar.sh` (S10) |
| 16 | **Cifrado de las conexiones (TLS)** | **No** | `ssl` está desactivado: desde el aula los datos viajan sin cifrar (el registro dice `no encryption`). `scram-sha-256` protege la contraseña, pero no lo que se consulta. Para hacerlo: certificado en `db/conf/`, `ssl = on` y `hostssl` en vez de `host` en las líneas del aula |
| 17 | Copias de seguridad probadas | Parcial | La copia y restauración de la base de la web está probada (`docs/comprobaciones.md`, prueba 8). Falta programar y probar la de `bifi` (`pg_dump -d bifi`), incluidos roles (`pg_dumpall --roles-only`) |
| 18 | Versión con parches | Parcial | Imagen fija `postgres:16` (recibe las versiones menores al reconstruir). No hay un procedimiento escrito de actualización periódica |
| 19 | Auditoría de lo que se hace dentro (no solo de quién entra) | No | No hay `log_statement` ni `pgaudit`. El panel deja `panel.acceso` (logins de la web). Para `bifi` bastaría `ALTER ROLE … SET log_statement = 'mod'` en las cuentas personales |
| 20 | Cuentas sin usar o de pruebas eliminadas | Sí | `resp_demo` borrado con `REASSIGN OWNED` / `DROP OWNED` / `DROP ROLE` |

### Qué queda por hacer, por orden

1. **TLS en las conexiones del aula** (punto 16). Es la carencia más importante: cualquiera en la red del
   aula puede leer lo que consulta una persona.
2. **Copia de `bifi` programada y una restauración probada** (punto 17).
3. **Registrar las modificaciones** de las cuentas personales (punto 19).

## Los registros de uso son datos personales

La tabla `negocio.usos` guarda, para cada sesión de cálculo, **quién** (una persona identificada por su
usuario, que en `negocio.usuarios` va unido a su nombre), **cuándo**, **en qué máquina** y **cuánto
tiempo**. Es un dato personal según el RGPD y la LOPDGDD: con él se puede saber cuándo trabaja cada
investigador, cuánto produce y en qué proyectos está, e incluso deducir horarios o ausencias. Por eso:

- **Necesidad de conocer.** Cada investigador ve solo su consumo (`mi_consumo`), cada responsable solo el
  total de sus proyectos (`factura`), y el detalle por persona solo lo tienen el panel y la administración
  del CESAR. Nadie más puede leer la tabla.
- **Integridad.** Nadie, salvo el dueño `bifi_dueno` (sin login), puede cambiar ni borrar un uso: ni el
  panel ni una cuenta personal. Así el registro sirve como prueba a la hora de facturar.
- **Finalidad.** Se recoge para facturar el uso del CESAR y repartirlo entre proyectos, no para evaluar el
  rendimiento de nadie. Cualquier otro uso necesitaría una base legal nueva e informar a las personas.
- **Conservación.** Hay que fijar cuánto tiempo se guardan los usos (por ejemplo, el plazo que exija la
  justificación económica de los proyectos) y borrarlos o anonimizarlos después. Hoy no hay plazo: es una
  tarea pendiente.
- **Tránsito.** Mientras no haya TLS (punto 16), estos datos viajan sin cifrar entre el aula y el servidor.
- **Otros registros personales.** `panel.acceso` (logins de la web, con lo que se escribió como usuario) y
  el registro del gestor (`docker compose logs db`, con usuarios e IPs) también lo son. Se rotan
  (`max-size: 10m`, 3 ficheros en `compose.yaml`) y solo los ve quien administra el servidor.
