# Panel del BIFI · Por qué PostgreSQL (IAW RA6 · R1)

## Gestores que se usan en desarrollo web

| Gestor | Tipo | Dónde se ve | Para qué encaja |
|---|---|---|---|
| **MySQL / MariaDB** | Relacional, libre (MariaDB es la bifurcación comunitaria de MySQL) | La pila LAMP clásica: WordPress, Drupal, Joomla, Moodle, la mayoría de hostings compartidos | Webs de contenido con muchas lecturas sencillas; fácil de administrar y lo soporta cualquier proveedor |
| **PostgreSQL** | Relacional, libre, muy fiel al estándar SQL | Aplicaciones con lógica de negocio, datos que no pueden quedar a medias, informes | Transacciones estrictas, restricciones ricas, esquemas y roles finos, vistas y consultas analíticas |
| **SQLite** | Relacional en un fichero, sin servidor | Prototipos, apps de escritorio o móviles, servicios pequeños (el Forgejo de la sede la usa) | Un solo proceso que escribe; nada que instalar |
| **SQL Server / Oracle** | Relacionales comerciales | Entornos corporativos (.NET, ERP) | Cuando ya están en la organización y hay licencias |
| **MongoDB, Redis…** | NoSQL (documentos, clave-valor) | Cachés, sesiones, colas, datos sin esquema fijo | Complementan a la relacional; no sustituyen a una base con reglas de integridad |

## Por qué el panel usa PostgreSQL

1. **Transacciones ACID de verdad.** Dar de alta un proyecto con sus miembros iniciales, o cambiar un
   miembro, va en una transacción (`crear_proyecto()`, `gestionar_miembros()` en `panel/comun/proyectos.php`).
   Si falla cualquier paso (responsable que no existe, miembro que no es investigador, código repetido),
   `rollBack()` y no queda un proyecto huérfano (prueba B4). El DDL también es transaccional: `db/init/04_bifi.sh`
   crea esquemas, tablas, vistas y permisos dentro de un `BEGIN … COMMIT`.
2. **Integridad en la propia base**, no solo en PHP: `CHECK` del formato del código (`^[A-Z]{3}-[0-9]{4}$`),
   de perfiles, tarifas, núcleos y horas; claves ajenas entre proyectos, miembros, usos y usuarios. Si algo
   se escapara de `validar_proyecto()`, la base lo rechaza igual.
3. **Roles y esquemas para el mínimo privilegio.** Los datos están en el esquema `negocio`, cuyo dueño es el
   administrador: el rol `panel` solo tiene `SELECT`, `INSERT` o `DELETE` en lo que usa cada página, y no
   puede crear ni borrar tablas ahí. Lo propio de la aplicación (`panel.acceso`) va en el esquema `panel`,
   del que el rol `panel` sí es dueño. Las personas (`ana`…`cesar`) entran con su cuenta y solo ven sus vistas (`mi_consumo`, `factura`), por grupo. Hay además límite de conexiones
   y `statement_timeout` por rol.
4. **Vistas analíticas.** `negocio.consumo` (núcleo-horas e importe por persona y proyecto) y
   `negocio.factura_proyecto` (factura estimada de cada proyecto) agregan en el servidor. Cada pantalla pide
   el resultado en una consulta, en vez de traerse todos los usos y sumarlos en PHP o lanzar una consulta
   por fila (N+1). El precio de cada tarifa queda en un único sitio.
5. **Preparadas reales en el servidor.** Con `PDO::ATTR_EMULATE_PREPARES = false`, `pdo_pgsql` manda la
   consulta y los datos por separado: un dato nunca llega a interpretarse como SQL.
6. **Colación ICU `es-ES`.** La ordenación de nombres con tildes y ñ es la misma en cualquier sistema
   (ASGBD RA2, P7).

## Por qué el WordPress de la sede usa MariaDB

> El WordPress no forma parte de este repositorio (en `compose.yaml` no hay ningún servicio de WordPress ni
> de MariaDB), así que aquí solo se explica por qué esa combinación es la habitual.

- **WordPress solo funciona con MySQL o MariaDB.** Su núcleo y casi todos sus plugins escriben SQL propio
  de MySQL a través de `wpdb`; no hay soporte oficial para PostgreSQL.
- **Es lo que espera todo su ecosistema**: imágenes Docker oficiales, copias con `mysqldump`, guías y
  proveedores de hosting.
- **La carga de una web de contenido es otra**: muchas lecturas de entradas y páginas, pocas escrituras y
  casi ninguna transacción con varias tablas. Ahí MariaDB va sobrado y es más sencilla de administrar.
- **MariaDB y no MySQL**: es libre (GPL) sin edición comercial aparte, es compatible con MySQL para
  WordPress y es la que traen por defecto Debian y Ubuntu.

Cada aplicación lleva el gestor que mejor le va: el panel necesita integridad, transacciones y roles finos
(PostgreSQL); el WordPress, el gestor para el que está hecho (MariaDB). Tenerlos separados también aísla los
fallos: un problema en uno no tumba al otro.
