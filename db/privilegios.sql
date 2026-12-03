-- db/privilegios.sql · Quién puede hacer qué en bifi (ASGBD RA3: S3, S4, S5)
--
-- Lo lanza db/init/04_bifi.sh, como administrador y conectado a bifi, al crear la base y en cada
-- sudo ./instalar.sh (compose.yaml lo monta en /etc/postgresql/privilegios.sql):
--   psql -d bifi -v base=<BIFI_DB> -v usuario_panel=<BIFI_PANEL_USER> -f privilegios.sql
--
-- Reglas:
--   1. Los permisos van a los GRUPOS (investigadores, responsables, administracion) y al rol de la
--      aplicación (panel). NUNCA a una persona (ana, luis, marta, jorge, cesar): reciben lo de su grupo.
--   2. Primero se quita todo y luego se da lo justo. Así se puede repetir, y si en una versión anterior
--      hubo más permisos, no se quedan.
--   3. bifi_dueno es el dueño de negocio y de todo lo que contiene. Como no puede entrar (NOLOGIN), nadie
--      con una conexión normal puede hacer DROP, ALTER ni cambiar los permisos de esos objetos.
--   4. PUBLIC (cualquier rol) no tiene nada: ni CONNECT en bifi ni CREATE en ningún esquema.
-- Todo en una transacción: o se aplica entero o no cambia nada.

\set ON_ERROR_STOP on
BEGIN;

-- ------------------------------------------------------------------ Base (S5)
-- Por defecto toda base da a PUBLIC CONNECT y TEMPORARY. Fuera. Entran el panel y los tres grupos.
REVOKE ALL     ON DATABASE :"base" FROM PUBLIC;
REVOKE ALL     ON DATABASE :"base" FROM ana, luis, marta, jorge, cesar, bifi_dueno;
GRANT  CONNECT ON DATABASE :"base" TO :"usuario_panel", investigadores, responsables, administracion;

-- ------------------------------------------------------------------ Esquemas (S4, S5)
-- public: vacío y sin permisos para nadie (desde PostgreSQL 15 PUBLIC ya no crea ahí, pero sí lo usa).
-- negocio: solo USAGE (entrar a ver qué hay), nunca CREATE: nadie más que bifi_dueno crea objetos.
-- panel: su dueño es el rol del panel; los demás, nada.
REVOKE ALL ON SCHEMA public, negocio, panel FROM PUBLIC;
REVOKE ALL ON SCHEMA public, negocio, panel FROM investigadores, responsables, administracion,
                                                ana, luis, marta, jorge, cesar;
REVOKE ALL ON SCHEMA public, negocio       FROM :"usuario_panel";
GRANT USAGE ON SCHEMA negocio TO :"usuario_panel", investigadores, responsables, administracion;

-- ------------------------------------------------------------------ Tablas y vistas de negocio
-- Todo fuera para todos, y después lo de cada uno. (Quitar el permiso de una tabla quita también los
-- permisos por columna que tuviera.)
REVOKE ALL ON ALL TABLES IN SCHEMA negocio
       FROM PUBLIC, :"usuario_panel", investigadores, responsables, administracion,
            ana, luis, marta, jorge, cesar;

-- panel (S4) · Lo que usa cada pantalla (matriz en db/README.md). Sin UPDATE en ninguna tabla, sin DELETE
-- más que en miembros, y nada en usos que no sea leer: el consumo lo registra el CESAR.
GRANT SELECT                 ON negocio.usuarios, negocio.usos                   TO :"usuario_panel";
GRANT SELECT                 ON negocio.consumo, negocio.factura_proyecto        TO :"usuario_panel";
GRANT SELECT, INSERT         ON negocio.proyectos                                TO :"usuario_panel";
GRANT SELECT, INSERT, DELETE ON negocio.miembros                                 TO :"usuario_panel";

-- investigadores (S3, S6) · Solo su consumo, a través de la vista que filtra por current_user. Ninguna
-- tabla: ni usos, ni consumo sin filtrar.
GRANT SELECT ON negocio.mi_consumo TO investigadores;

-- responsables (S3, S6) · Solo la factura de sus proyectos (vista filtrada por current_user). Los
-- miembros los gestionan desde el panel, que lo hace con su propio rol: por SQL no tienen nada más.
GRANT SELECT ON negocio.factura TO responsables;

-- administracion (S3) · Ve todo lo de negocio y da de alta proyectos (con sus miembros iniciales, como
-- el panel). No ve los hashes de las contraseñas del panel: en usuarios, solo esas tres columnas.
-- No borra ni cambia nada: sin UPDATE ni DELETE.
GRANT SELECT ON negocio.proyectos, negocio.miembros, negocio.usos, negocio.uso,
                negocio.consumo, negocio.factura_proyecto                        TO administracion;
GRANT SELECT (usuario, nombre, perfil) ON negocio.usuarios                       TO administracion;
GRANT INSERT ON negocio.proyectos, negocio.miembros                              TO administracion;

-- ------------------------------------------------------------------ Lo que se cree más adelante
-- Las funciones nuevas se pueden ejecutar por PUBLIC por defecto. En negocio, las que cree bifi_dueno no:
-- habría que darlas expresamente.
ALTER DEFAULT PRIVILEGES FOR ROLE bifi_dueno IN SCHEMA negocio REVOKE EXECUTE ON FUNCTIONS FROM PUBLIC;

COMMIT;
