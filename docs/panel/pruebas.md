# Panel del BIFI · Pruebas (IAW RA5 y RA6)

Pruebas del panel (`panel/`) con los usuarios de ejemplo (`ana`, `luis`, `marta`, `jorge`, `cesar`;
contraseña `bifi2026`). Las que se hacen por HTTP están todas en un script:

    bash panel/pruebas/probar-panel.sh http://panel.huesca.empresa.lan

Los permisos de la base (esquemas `negocio` y `panel`) los prueba `sudo ./db/pruebas/probar.sh`.

> **Resultado real: pendiente.** En el equipo donde se ha preparado este documento no hay PHP ni Docker.
> Hay que lanzar las órdenes en la VM de la sede y copiar lo que devuelven, con la fecha. Hasta entonces
> esa columna no es una evidencia.

**Numeración.** Las pruebas A (RA5) son las de `panel/readme.md` y el script: A1–A10, A8b, A8c; A6 y A11 no
existen en el proyecto. De las pruebas B (RA6), el enunciado que hay en este repositorio solo dice qué
comprueban B2, B3, B4, B7, B8, B9 y B10. B1, B5 y B6 llevan la prueba que corresponde al requisito indicado,
y su número **hay que confirmarlo con el enunciado**.

## Preparación

Todos los formularios llevan código CSRF, así que antes de cada POST hay que sacarlo de la página:

```bash
P=http://panel.huesca.empresa.lan
csrf()   { curl -s -b "$1.txt" -c "$1.txt" "$P/$2" | grep -o 'name="csrf" value="[^"]*"' | head -1 | cut -d'"' -f4; }
entrar() { rm -f "$1.txt"; curl -s -o /dev/null -w '%{http_code}\n' -b "$1.txt" -c "$1.txt" \
             -d "usuario=$1" -d clave=bifi2026 -d "csrf=$(csrf "$1" login.php)" "$P/login.php"; }
codigo() { curl -s -o /dev/null -w '%{http_code}\n' -b "$1.txt" -c "$1.txt" "${@:2}"; }
sql()    { docker exec -u postgres mi-postgres psql -d bifi -tAc "$1"; }
```

## RA5 · Formularios, login y perfiles

| Prueba | Orden ejecutada | Resultado esperado | Resultado real obtenido | Explicación (si difiere) |
|---|---|---|---|---|
| P1 | `curl -s -o /dev/null -w '%{http_code} %{redirect_url}\n' $P/index.php` | `302` hacia `login.php` | Pendiente | |
| A1 | `entrar marta` (comparar `PHPSESSID` antes y después en `marta.txt`) | `302` a `index.php`; la cookie de sesión cambia | Pendiente | |
| A2 | POST a `login.php` con `marta`/`mala` y con `pepe`/`mala` | El mismo texto en los dos: «Usuario o contraseña incorrectos.» | Pendiente | |
| CSRF login | `curl -d usuario=marta -d clave=bifi2026 $P/login.php` (sin `csrf`) | `400`, no entra | Pendiente | |
| A3 | `curl -s -b marta.txt $P/index.php \| grep -o 'Responsable de proyecto'` | La cabecera dice «Marta Gil · Responsable de proyecto» | Pendiente | |
| A5 | `curl -s -b ana.txt $P/index.php \| grep -c 'Nuevo proyecto'`, y lo mismo con `cesar.txt` | `ana`: 0; `cesar`: «Nuevo proyecto» y «Estado de la base» | Pendiente | |
| A8 (ana) | `curl -s -b ana.txt $P/index.php \| grep -o '[A-Z]\{3\}-[0-9]\{4\}' \| sort -u` | Solo `BIO-0001`; en el detalle, «Tu consumo» con solo lo suyo | Pendiente | |
| A8 (marta) | `curl -s -b marta.txt "$P/proyecto.php?codigo=BIO-0001" \| grep -o 'Consumo por persona\|Ana Lorente\|estimación'` | Consumo de sus miembros (Ana Lorente) y la estimación en € | Pendiente | |
| A8 (cesar) | `curl -s -b cesar.txt $P/index.php \| grep -o '[A-Z]\{3\}-[0-9]\{4\}' \| sort -u` | `BIO-0001`, `FIS-0002` y las altas que haya | Pendiente | |
| A4 (perfil) | `codigo marta $P/proyecto-nuevo.php` | `403` | Pendiente | |
| A4 (URL ajena) | `codigo ana "$P/proyecto.php?codigo=FIS-0002"` y `codigo marta "$P/proyecto.php?codigo=FIS-0002"` | `404` y `404` (nunca `403`) | Pendiente | |
| A8c (ana) | `codigo ana -d accion=anadir -d investigador=luis -d "csrf=$(csrf ana 'proyecto.php?codigo=BIO-0001')" "$P/proyecto.php?codigo=BIO-0001"` | `403` (lo ve pero no lo gestiona) | Pendiente | |
| A8c (marta) | `codigo marta -d accion=anadir -d investigador=ana -d "csrf=$(csrf marta index.php)" "$P/proyecto.php?codigo=FIS-0002"` | `404` (proyecto ajeno) | Pendiente | |
| CSRF | `codigo marta -d accion=anadir -d investigador=luis "$P/proyecto.php?codigo=BIO-0001"` (sin `csrf`) | `400`, no cambia nada | Pendiente | |
| A8b | `marta` añade a `luis` en `BIO-0001` y luego lo quita (`accion=anadir` / `accion=quitar`) | `302` a `proyecto.php?codigo=BIO-0001` (PRG); aparece y desaparece de «Miembros» | Pendiente | |
| A8b (validación) | `marta` intenta añadir a `jorge` | «Ese usuario no es un investigador.» | Pendiente | |
| A7 (datos malos) | `cesar`: POST a `proyecto-nuevo.php` con `codigo=x`, `titulo=ab`, `tarifa=gratis`, `responsable=ana` | `200`, 4 mensajes (uno por campo), campos repoblados, no se guarda | Pendiente | |
| A7 (datos buenos) | `cesar`: `codigo=BIO-0003`, título de 5–120 caracteres, `tarifa=academica`, `responsable=marta` | `302` a `proyecto.php?codigo=BIO-0003`; sale en `index.php` | Pendiente | |
| A7 (repetido) | Repetir el mismo POST | «Ya existe un proyecto con ese código.» | Pendiente | |
| A9 | Alta con título `<script>alert("XSS")</script>`; `curl -s -b cesar.txt $P/index.php \| grep -o '&lt;script&gt;[^<]*'` | En el HTML, `&lt;script&gt;alert(&quot;XSS&quot;)&lt;/script&gt;`; no se ejecuta | Pendiente | |
| Salir por GET | `codigo marta $P/logout.php; codigo marta $P/index.php` | La segunda da `200`: por GET no se cierra la sesión | Pendiente | |
| A10 | `cp marta.txt vieja.txt`; `codigo marta -d "csrf=$(csrf marta index.php)" $P/logout.php`; `codigo vieja $P/index.php` | Antes de salir, `200`; después, con la cookie vieja, `302` a `login.php` | Pendiente | |

## RA6 · El panel con PostgreSQL

| Prueba | Orden ejecutada | Resultado esperado | Resultado real obtenido | Explicación (si difiere) |
|---|---|---|---|---|
| B1 *(número por confirmar)* · R2 | `docker exec panel php -m \| grep -i pdo_pgsql; grep -rn phpinfo panel/` | `pdo_pgsql` en la lista; el `grep` de `phpinfo` sale vacío | Pendiente | |
| B2 · R5 | `grep -rn "leer_datos\|guardar_datos\|json_decode" panel/` | Salida vacía | Pendiente | |
| B3 · R5 | `entrar ana; codigo ana "$P/proyecto.php?codigo=FIS-0002"`; `curl -s -b ana.txt $P/index.php \| grep -c FIS-0002` | `404` y `0`: el `WHERE` no devuelve lo ajeno | Pendiente | |
| B4 · R6 | `entrar cesar`; POST a `proyecto-nuevo.php` con `codigo=TST-9001`, `responsable=noexiste`, `miembros[]=ana`; luego `sql "SELECT count(*) FROM negocio.proyectos WHERE codigo = 'TST-9001'"` y `sql "SELECT count(*) FROM negocio.miembros WHERE proyecto = 'TST-9001'"` | Error «Elige un responsable de la lista.»; `0` y `0`: nada a medias | Pendiente | |
| B4 (miembro hijo) · R6 | El mismo POST con `responsable=marta`, `miembros[]=ana`, `miembros[]=jorge`, y los mismos dos `count(*)` | «Los miembros tienen que ser investigadores de la lista.»; `0` y `0` | Pendiente | |
| B5 *(número por confirmar)* · R6 | `marta` añade a `luis` en `BIO-0001`: `sql "SELECT usuario FROM negocio.miembros WHERE proyecto = 'BIO-0001'"`; luego lo quita y se repite | `luis` aparece y desaparece; cada cambio en su transacción (`gestionar_miembros()`) | Pendiente | |
| B6 *(número por confirmar)* · R3 | `grep -rn 'EMULATE_PREPARES\|ERRMODE' panel/comun/bd.php`; `grep -rn 'query(' panel/comun panel/public` | `false` y `ERRMODE_EXCEPTION`; ninguna consulta sin preparar | Pendiente | |
| B7 · R3 | `docker compose stop db`; `curl -s -w '\n%{http_code}\n' -b marta.txt $P/index.php`; `docker compose logs --since 1m panel \| grep 'panel:'`; `docker compose start db` | `503` con «El panel no puede consultar sus datos en este momento…», sin nombres de servidor, usuario ni trazas; el detalle sale solo en los logs | Pendiente | |
| B8 · R3 | `BIFI_PANEL_PASSWORD=mala docker compose up -d panel`; `curl -s -w '\n%{http_code}\n' $P/login.php -d usuario=marta -d clave=bifi2026 -d "csrf=$(csrf marta login.php)" -b marta.txt`; `docker compose logs --since 1m panel \| grep 'password authentication failed'`; `docker compose up -d panel` | `503` con el mensaje general; «password authentication failed» solo en los logs | Pendiente | |
| B9 · R4 | Tres intentos: `marta`/`bifi2026`, `marta`/`mala`, `pepe`/`mala`; luego `sql "SELECT usuario, fecha, entro FROM panel.acceso ORDER BY id DESC LIMIT 3"` | 3 filas: `pepe\|…\|f`, `marta\|…\|f`, `marta\|…\|t` | Pendiente | |
| B10 · R9 | `grep -rn -A6 'foreach\|while' panel/comun panel/public \| grep -E 'consultar\|prepare\|query'`; número de consultas y `ab -n 500 -c 10` según `docs/panel/rendimiento.md` | El `grep` sale vacío; número de consultas fijo por pantalla; resultados en `rendimiento.md` | Pendiente | |

## Qué comprueba cada prueba B en el código

| Prueba | Dónde está |
|---|---|
| B1 | `panel/Dockerfile` (`docker-php-ext-install pdo_pgsql`) |
| B2 | `panel/comun/proyectos.php`: el listado y el detalle se leen con `JOIN` y vistas; ya no hay `json_agg` + `json_decode` |
| B3 | `SQL_VISIBLES` en `panel/comun/proyectos.php`: el único parámetro es el usuario de `$_SESSION` y el perfil se lee de la base |
| B4, B5 | `crear_proyecto()` y `gestionar_miembros()`: `beginTransaction()`, `commit()`, `rollBack()` |
| B6 | `conectar_bifi()` y `consultar()` en `panel/comun/bd.php` |
| B7, B8 | `bd()` en `panel/comun/bd.php` (`try/catch` + `error_log()` + `503`) y el manejador de `arranque.php` |
| B9 | `registrar_acceso()` en `panel/comun/sesion.php`; esquema `panel` en `db/init/04_bifi.sh` |
| B10 | Vistas `negocio.consumo` y `negocio.factura_proyecto` en `db/init/04_bifi.sh`; `proyectos_visibles()`, `consumo_de()` |
