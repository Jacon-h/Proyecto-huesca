<?php
// Proyectos, miembros y consumo (RA5 i, RA6). Todo sale del esquema negocio de la base bifi.
declare(strict_types=1);

require_once __DIR__ . '/funciones.php';
require_once __DIR__ . '/bd.php';

/**
 * (RA5 i, R5) La regla de aislamiento, en SQL y en un único sitio. Todas las consultas que enseñan algo
 * de un proyecto empiezan por aquí y leen de «visibles», nunca de negocio.proyectos directamente.
 *
 * Su único parámetro es el usuario de la sesión ($_SESSION, nunca $_GET ni $_POST). El perfil no se toma
 * de la sesión sino de la base: si alguien cambia de perfil, vale en la siguiente petición.
 *   - cesar:        todos los proyectos
 *   - responsable:  los que dirige
 *   - investigador: aquellos en los que es miembro
 * Cualquier otro caso (perfil desconocido, usuario borrado) no ve nada.
 */
const SQL_VISIBLES = <<<'SQL'
    WITH yo AS (
        SELECT usuario, perfil FROM negocio.usuarios WHERE usuario = ?
    ),
    visibles AS (
        SELECT p.codigo, p.titulo, p.responsable, p.tarifa,
               yo.usuario AS mi_usuario, yo.perfil AS mi_perfil
        FROM negocio.proyectos p
        CROSS JOIN yo
        WHERE yo.perfil = 'cesar'
           OR (yo.perfil = 'responsable'  AND p.responsable = yo.usuario)
           OR (yo.perfil = 'investigador' AND EXISTS (SELECT 1 FROM negocio.miembros m
                                                      WHERE m.proyecto = p.codigo
                                                        AND m.usuario = yo.usuario))
    )
    SQL;

/**
 * (RA5 i) Qué consumo se ve de un proyecto visible: un investigador, solo el suyo; el responsable y el
 * CESAR, el de todos los miembros. Condición sobre «visibles» (alias v) y la vista negocio.consumo o la
 * tabla negocio.usos (alias c, las dos tienen la columna usuario).
 */
const SQL_CONSUMO_VISIBLE = "(v.mi_perfil <> 'investigador' OR c.usuario = v.mi_usuario)";

/** (RA5 i). Quién cambia los miembros de un proyecto: su responsable o el CESAR. */
function puede_gestionar(array $u, array $proyecto): bool
{
    return $u['perfil'] === 'cesar'
        || ($u['perfil'] === 'responsable' && $proyecto['responsable'] === $u['usuario']);
}

/**
 * (R5, R9) El listado de index.php en una sola consulta: los proyectos que ve el usuario, con el nombre
 * del responsable y su consumo (de la vista negocio.consumo). Sin consultas dentro de bucles (B10).
 */
function proyectos_visibles(array $u): array
{
    return consultar(SQL_VISIBLES . '
        SELECT v.codigo, v.titulo, v.responsable, r.nombre AS nombre_responsable, v.tarifa,
               coalesce(sum(c.nucleo_horas), 0) AS nucleo_horas,
               coalesce(sum(c.importe), 0)      AS importe
        FROM visibles v
        JOIN negocio.usuarios r ON r.usuario = v.responsable
        LEFT JOIN negocio.consumo c ON c.proyecto = v.codigo AND ' . SQL_CONSUMO_VISIBLE . '
        GROUP BY v.codigo, v.titulo, v.responsable, r.nombre, v.tarifa
        ORDER BY v.codigo', [$u['usuario']])->fetchAll();
}

/**
 * (R5) Un proyecto, solo si el usuario lo puede ver; si no, null (y la página da 404, exista o no).
 * Trae la factura estimada de negocio.factura_proyecto (R9).
 */
function proyecto_visible(array $u, string $codigo): ?array
{
    $fila = consultar(SQL_VISIBLES . '
        SELECT v.codigo, v.titulo, v.responsable, r.nombre AS nombre_responsable, v.tarifa,
               f.nucleo_horas, f.importe
        FROM visibles v
        JOIN negocio.usuarios r         ON r.usuario = v.responsable
        JOIN negocio.factura_proyecto f ON f.proyecto = v.codigo
        WHERE v.codigo = ?', [$u['usuario'], $codigo])->fetch();
    return $fila === false ? null : $fila;
}

/** Los miembros de un proyecto visible, con su nombre. */
function miembros_de(array $u, string $codigo): array
{
    return consultar(SQL_VISIBLES . '
        SELECT m.usuario, n.nombre
        FROM visibles v
        JOIN negocio.miembros m ON m.proyecto = v.codigo
        JOIN negocio.usuarios n ON n.usuario = m.usuario
        WHERE v.codigo = ?
        ORDER BY n.nombre', [$u['usuario'], $codigo])->fetchAll();
}

/** (R9) El consumo por persona de un proyecto visible, de la vista negocio.consumo. */
function consumo_de(array $u, string $codigo): array
{
    return consultar(SQL_VISIBLES . '
        SELECT c.usuario, n.nombre, c.nucleo_horas, c.importe
        FROM visibles v
        JOIN negocio.consumo  c ON c.proyecto = v.codigo
        JOIN negocio.usuarios n ON n.usuario = c.usuario
        WHERE v.codigo = ? AND ' . SQL_CONSUMO_VISIBLE . '
        ORDER BY n.nombre', [$u['usuario'], $codigo])->fetchAll();
}

/** El consumo de un proyecto visible repartido por máquina (con la misma regla que consumo_de()). */
function consumo_por_maquina(array $u, string $codigo): array
{
    return consultar(SQL_VISIBLES . '
        SELECT c.maquina, sum(c.nucleos * c.horas) AS nucleo_horas, count(*) AS sesiones
        FROM visibles v
        JOIN negocio.usos c ON c.proyecto = v.codigo
        WHERE v.codigo = ? AND ' . SQL_CONSUMO_VISIBLE . '
        GROUP BY c.maquina
        ORDER BY nucleo_horas DESC', [$u['usuario'], $codigo])->fetchAll();
}

function usuarios_con_perfil(string $perfil): array
{
    return consultar('SELECT usuario, nombre FROM negocio.usuarios WHERE perfil = ? ORDER BY nombre', [$perfil])->fetchAll();
}

function existe_proyecto(string $codigo): bool
{
    return consultar('SELECT 1 FROM negocio.proyectos WHERE codigo = ?', [$codigo])->fetchColumn() !== false;
}

/**
 * (RA5 f). Valida el formulario de alta (solo lo usa el CESAR). Devuelve [proyecto, errores]:
 * si no hay errores, el proyecto está listo para guardar. Nada de lo que llega del navegador se da
 * por bueno. La base tiene además sus propias restricciones (CHECK, claves), por si algo se escapa.
 *
 * - Código: tres letras, un guion y cuatro cifras (BIO-0003), y que no exista ya.
 * - Título: entre 5 y 120 caracteres.
 * - Tarifa: una de TARIFAS.
 * - Responsable: tiene que existir y tener perfil de responsable.
 * - Miembros iniciales (opcional): cada uno tiene que ser un investigador.
 *
 * Cada error, en $errores['campo'] con un mensaje que entienda quien rellena el formulario.
 */
function validar_proyecto(array $entrada): array
{
    $errores = [];
    $miembros = is_array($entrada['miembros'] ?? null) ? $entrada['miembros'] : [];
    $proyecto = [
        'codigo'      => trim((string) ($entrada['codigo'] ?? '')),
        'titulo'      => trim((string) ($entrada['titulo'] ?? '')),
        'responsable' => trim((string) ($entrada['responsable'] ?? '')),
        'tarifa'      => trim((string) ($entrada['tarifa'] ?? '')),
        // Solo textos, sin repetidos. Un miembros[x][]=... manipulado no llega como array anidado.
        'miembros'    => array_values(array_unique(array_filter($miembros, 'is_string'))),
    ];

    if (!preg_match('/^[A-Z]{3}-[0-9]{4}$/', $proyecto['codigo'])) {
        $errores['codigo'] = 'El código son tres letras mayúsculas, un guion y cuatro cifras (por ejemplo, BIO-0003).';
    } elseif (existe_proyecto($proyecto['codigo'])) {
        $errores['codigo'] = 'Ya existe un proyecto con ese código.';
    }

    // mb_strlen cuenta caracteres, no bytes: una ñ es uno (igual que char_length en PostgreSQL).
    $largo = mb_strlen($proyecto['titulo']);
    if ($largo < 5 || $largo > 120) {
        $errores['titulo'] = 'El título tiene que tener entre 5 y 120 caracteres.';
    }

    if (!array_key_exists($proyecto['tarifa'], TARIFAS)) {
        $errores['tarifa'] = 'Elige una tarifa de la lista.';
    }

    $responsables = array_column(usuarios_con_perfil('responsable'), 'usuario');
    if (!in_array($proyecto['responsable'], $responsables, true)) {
        $errores['responsable'] = 'Elige un responsable de la lista.';
    }

    $investigadores = array_column(usuarios_con_perfil('investigador'), 'usuario');
    if (array_diff($proyecto['miembros'], $investigadores) !== []) {
        $errores['miembros'] = 'Los miembros tienen que ser investigadores de la lista.';
    }

    return [$proyecto, $errores];
}

/**
 * (R6) Guarda un proyecto ya validado y sus miembros iniciales en UNA transacción: o entra todo o no
 * queda nada. Si falla cualquier paso (responsable que no existe, un miembro que no es investigador, el
 * código ya cogido...), rollBack() y en negocio.proyectos no queda un proyecto a medias (B4).
 * Devuelve los errores por campo, o [] si se ha guardado.
 *
 * validar_proyecto() ya comprueba todo eso, pero entre la validación y el INSERT otra persona puede dar
 * de alta el mismo código: la clave primaria lo impide (23505) y aquí se recoge como un error del campo.
 */
function crear_proyecto(array $p): array
{
    $bd = bd();
    $bd->beginTransaction();
    try {
        consultar('INSERT INTO negocio.proyectos (codigo, titulo, responsable, tarifa) VALUES (?, ?, ?, ?)',
                  [$p['codigo'], $p['titulo'], $p['responsable'], $p['tarifa']]);

        // Todos los miembros con una sola sentencia. La lista viaja como un único parámetro (los usuarios
        // solo llevan [a-z0-9_], nunca comas) y solo entran los que de verdad son investigadores.
        if ($p['miembros'] !== []) {
            $insertados = consultar("INSERT INTO negocio.miembros (proyecto, usuario)
                                     SELECT ?::varchar, usuario FROM negocio.usuarios
                                     WHERE perfil = 'investigador' AND usuario = ANY (string_to_array(?, ','))",
                                    [$p['codigo'], implode(',', $p['miembros'])])->rowCount();
            if ($insertados !== count($p['miembros'])) {
                $bd->rollBack();
                return ['miembros' => 'Los miembros tienen que ser investigadores de la lista.'];
            }
        }

        $bd->commit();
        return [];
    } catch (PDOException $ex) {
        $bd->rollBack();
        return match ($ex->getCode()) {
            '23505' => ['codigo' => 'Ya existe un proyecto con ese código.'],         // unique_violation
            '23503' => ['responsable' => 'Elige un responsable de la lista.'],        // foreign_key_violation
            default => throw $ex,
        };
    }
}

/**
 * (RA5 f, R6). Añade o quita un investigador de un proyecto (formulario de proyecto.php).
 * $entrada['accion'] es 'anadir' o 'quitar'; $entrada['investigador'], el usuario.
 * Devuelve un mensaje de error, o '' si ha ido bien.
 *
 * La página ya ha comprobado puede_gestionar(), y aun así la sentencia vuelve a exigir en su WHERE que
 * quien la lanza (el usuario de la sesión) sea el responsable del proyecto o el CESAR. Va en una
 * transacción: si no cambia exactamente una fila, rollBack() y no se toca nada.
 */
function gestionar_miembros(array $u, array $proyecto, array $miembros, array $entrada): string
{
    $accion = (string) ($entrada['accion'] ?? '');
    $investigador = trim((string) ($entrada['investigador'] ?? ''));

    if (!in_array($accion, ['anadir', 'quitar'], true)) {
        return 'Acción no válida.';
    }

    // Solo se puede añadir o quitar a un investigador que existe (el panel no crea usuarios).
    $investigadores = array_column(usuarios_con_perfil('investigador'), 'usuario');
    if (!in_array($investigador, $investigadores, true)) {
        return 'Ese usuario no es un investigador.';
    }

    $es_miembro = in_array($investigador, array_column($miembros, 'usuario'), true);
    if ($accion === 'anadir' && $es_miembro) {
        return 'Ya es miembro del proyecto.';
    }
    if ($accion === 'quitar' && !$es_miembro) {
        return 'No es miembro del proyecto.';
    }

    $bd = bd();
    $bd->beginTransaction();
    try {
        if ($accion === 'anadir') {
            $cambiadas = consultar("INSERT INTO negocio.miembros (proyecto, usuario)
                                    SELECT p.codigo, ?::varchar
                                    FROM negocio.proyectos p
                                    JOIN negocio.usuarios yo ON yo.usuario = ?
                                    WHERE p.codigo = ?
                                      AND (yo.perfil = 'cesar' OR (yo.perfil = 'responsable' AND p.responsable = yo.usuario))
                                    ON CONFLICT DO NOTHING",
                                   [$investigador, $u['usuario'], $proyecto['codigo']])->rowCount();
        } else {
            $cambiadas = consultar("DELETE FROM negocio.miembros m
                                    USING negocio.proyectos p, negocio.usuarios yo
                                    WHERE m.proyecto = p.codigo AND p.codigo = ? AND m.usuario = ?
                                      AND yo.usuario = ?
                                      AND (yo.perfil = 'cesar' OR (yo.perfil = 'responsable' AND p.responsable = yo.usuario))",
                                   [$proyecto['codigo'], $investigador, $u['usuario']])->rowCount();
        }
        if ($cambiadas !== 1) {
            $bd->rollBack();
            return 'No se ha podido cambiar: vuelve a cargar la página.';
        }
        $bd->commit();
        return '';
    } catch (Throwable $ex) {
        $bd->rollBack();
        throw $ex;
    }
}
