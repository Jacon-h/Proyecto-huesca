# Panel del BIFI · Rendimiento de la vista de consumo (IAW RA6 · R10)

> **Resultados pendientes.** Este documento tiene el procedimiento y la tabla preparada. Las cifras hay que
> sacarlas en la VM de la sede: aquí no hay ninguna medida inventada.

## Qué se compara

| | Antes (commit `96f6cb1`) | Después (versión actual) |
|---|---|---|
| Aislamiento | Se leían **todos** los proyectos y se filtraban en PHP con `puede_ver()` | `WHERE` en SQL con el usuario de la sesión (`SQL_VISIBLES`) |
| Consumo | Se traían todas las filas de `usos` y se sumaban en PHP; precio en una constante de PHP | Vistas `negocio.consumo` y `negocio.factura_proyecto`: la base devuelve el total |
| Nombres | Una consulta aparte con todos los usuarios (`nombre_de()`) | `JOIN` con `negocio.usuarios` en la misma consulta |
| Consultas en `proyecto.php` (marta) | Número por medir (paso 2) | 4 fijas, más 1 de investigadores si gestiona: no depende del número de filas |
| Consultas en `index.php` (ana) | Número por medir (paso 2); con el cambio intermedio de RA5 había 1 por proyecto (N+1) | 1 |

## Procedimiento

### 1. Cookie de `marta`

```bash
P=http://panel.huesca.empresa.lan
csrf() { curl -s -b "$1" -c "$1" "$P/$2" | grep -o 'name="csrf" value="[^"]*"' | head -1 | cut -d'"' -f4; }
rm -f marta.txt
curl -s -o /dev/null -b marta.txt -c marta.txt -d usuario=marta -d clave=bifi2026 \
     -d "csrf=$(csrf marta.txt login.php)" "$P/login.php"
COOKIE=$(awk '$6 == "PHPSESSID" {print $7}' marta.txt)
```

### 2. Cuántas consultas hace cada pantalla

Registro de sentencias del usuario `panel` solo mientras se mide (después se quita):

```bash
docker exec -u postgres mi-postgres psql -d bifi -c "ALTER ROLE panel SET log_statement = 'all'"
curl -s -o /dev/null -b marta.txt "$P/proyecto.php?codigo=BIO-0001"
docker compose logs --since 30s db | grep -c 'statement:'           # consultas de esa petición
docker exec -u postgres mi-postgres psql -d bifi -c "ALTER ROLE panel RESET log_statement"
```

### 3. Tiempo de las consultas con `microtime(true)`

`proyecto.php` mide desde el principio hasta antes de pintar y lo manda en la cabecera `Server-Timing`:

```bash
for i in $(seq 20); do
  curl -s -o /dev/null -D - -b marta.txt "$P/proyecto.php?codigo=BIO-0001" | grep -i '^server-timing'
done
```

Para la medida «antes», en la versión antigua hay que añadir temporalmente las mismas dos líneas en su
`proyecto.php` (`$inicio = microtime(true);` al principio y el `header('Server-Timing: …')` justo antes de
`cabecera()`).

### 4. Carga con `ab`

```bash
ab -n 500 -c 10 -C "PHPSESSID=$COOKIE" "$P/proyecto.php?codigo=BIO-0001"
```

Hay que comprobar que en la salida de `ab` salga `Non-2xx responses` en 0 (si sale, la cookie no valía y se
está midiendo la redirección a `login.php`).

**Ojo al leer la cifra:** las 500 peticiones usan la misma sesión, y PHP bloquea el fichero de sesión
mientras dura cada petición. Las 10 concurrentes de esa cookie se atienden una detrás de otra. Así que `ab`
mide sobre todo la latencia de cada petición; afecta igual al «antes» y al «después», y la comparación sigue
valiendo.

### 5. Antes y después

La versión antigua busca las tablas sin esquema (en `public`), y ahora están en `negocio`. Para medirla sin
tocar los datos, se le cambia al rol `panel` el `search_path` solo mientras dura la medida:

**Antes de nada, los cambios de RA6 tienen que estar en un commit**: `git checkout … -- panel/`
sobrescribe la carpeta sin preguntar.

```bash
# ANTES: solo el código del panel antiguo; la base se queda como está
git checkout 96f6cb1 -- panel/
docker exec -u postgres mi-postgres psql -d bifi -c "ALTER ROLE panel SET search_path = negocio"
docker compose up -d --build panel
# ... pasos 2-4 ...

# DESPUÉS
docker exec -u postgres mi-postgres psql -d bifi -c "ALTER ROLE panel RESET search_path"
git checkout HEAD -- panel/          # HEAD = el commit con los cambios de RA6
docker compose up -d --build panel
# ... pasos 2-4 ...
```

## Resultados

| Medida | Antes | Después | Explicación |
|---|---|---|---|
| Consultas en `proyecto.php?codigo=BIO-0001` (marta) | Pendiente | Pendiente | |
| Consultas en `index.php` (ana) | Pendiente | Pendiente | |
| `Server-Timing` `bd;dur` (mediana de 20) | Pendiente | Pendiente | |
| `ab`: Requests per second | Pendiente | Pendiente | |
| `ab`: Time per request (media) | Pendiente | Pendiente | |
| `ab`: percentil 95 | Pendiente | Pendiente | |
| `ab`: Failed / Non-2xx | Pendiente | Pendiente | |

Con los datos de ejemplo (5 usuarios, 2 proyectos, 4 usos) la diferencia de tiempo puede ser pequeña. Lo
importante es que el número de consultas ya no crece con el número de proyectos o de usos. Para verlo
crecer, se pueden meter usos de prueba como administrador antes de medir:

```bash
docker exec -u postgres mi-postgres psql -d bifi -c "INSERT INTO negocio.usos (proyecto, usuario, maquina, nucleos, horas, fecha)
  SELECT 'BIO-0001', 'ana', 'cierzo', 16, 1, current_date - (g % 300) FROM generate_series(1, 20000) g"
```

(Se quitan después con `DELETE FROM negocio.usos WHERE maquina = 'cierzo' AND nucleos = 16 AND horas = 1`.)
