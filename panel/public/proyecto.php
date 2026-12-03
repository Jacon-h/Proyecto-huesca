<?php
declare(strict_types=1);

require __DIR__ . '/../comun/arranque.php';

// (R10) Tiempo de las consultas de esta página, medido con microtime(true). Va en la cabecera
// Server-Timing (DevTools → Network → Timing, o curl -I): no ensucia la página ni da datos internos.
$inicio = microtime(true);

$u = exigir_login();
$codigo = (string) ($_GET['codigo'] ?? '');

// Aislamiento (RA5 i, R5): la consulta solo devuelve el proyecto si este usuario lo puede ver. Si no
// existe o no es suyo, lo mismo: 404. Un 403 confirmaría que el código existe.
$p = proyecto_visible($u, $codigo);
if ($p === null) {
    pagina_error(404, 'No hay ningún proyecto con ese código entre los tuyos.');
}
$miembros = miembros_de($u, $p['codigo']);
$gestiona = puede_gestionar($u, $p);

// Añadir o quitar investigadores: solo su responsable o el CESAR.
$error = '';
if ($_SERVER['REQUEST_METHOD'] === 'POST') {
    // (A8b, A8c) La autorización se comprueba aquí, en el servidor. Ocultar los botones no basta:
    // un POST hecho a mano (curl, DevTools) llega igual.
    if (!$gestiona) {
        pagina_error(403, 'Solo el responsable del proyecto o el CESAR cambian sus miembros.');
    }
    exigir_csrf();
    $error = gestionar_miembros($u, $p, $miembros, $_POST);
    if ($error === '') {
        redirigir('proyecto.php?codigo=' . urlencode($p['codigo']));  // PRG: recargar no repite el cambio
    }
}

// (R9) Consumo por persona (vista negocio.consumo) y por máquina. Un investigador solo recibe lo suyo.
$consumo = consumo_de($u, $p['codigo']);
$maquinas = consumo_por_maquina($u, $p['codigo']);
$investigadores = $gestiona ? usuarios_con_perfil('investigador') : [];

if ($u['perfil'] === 'investigador') {
    $nh = array_sum(array_map('floatval', array_column($consumo, 'nucleo_horas')));
    $importe = array_sum(array_map('floatval', array_column($consumo, 'importe')));
} else {
    // La factura estimada del proyecto entero, de la vista negocio.factura_proyecto.
    $nh = (float) $p['nucleo_horas'];
    $importe = (float) $p['importe'];
}
$sesiones = array_sum(array_map('intval', array_column($maquinas, 'sesiones')));
$mayor = $maquinas === [] ? 0.0 : (float) $maquinas[0]['nucleo_horas'];   // vienen ordenadas de mayor a menor

header(sprintf('Server-Timing: bd;dur=%.1f;desc="consultas"', (microtime(true) - $inicio) * 1000));

cabecera($p['codigo'] . ' · ' . $p['titulo'], $u);
$es_investigador = $u['perfil'] === 'investigador';
$en_proyecto = array_column($miembros, 'usuario');
?>
<div class="chips">
  <span class="chip"><small>Responsable</small><strong><?= e($p['nombre_responsable']) ?></strong></span>
  <span class="chip"><small>Tarifa</small><strong><span class="etiqueta etiqueta-<?= e($p['tarifa']) ?>"><?= e(TARIFAS[$p['tarifa']] ?? $p['tarifa']) ?></span></strong></span>
</div>

<section class="kpis">
  <div class="kpi"><small>Núcleo-horas</small><b data-contar="<?= round($nh, 1) ?>" data-dec="1"><?= numero($nh) ?></b></div>
  <div class="kpi"><small>Estimación (precios de ejemplo)</small><b data-contar="<?= round($importe, 2) ?>" data-dec="2" data-sufijo=" €"><?= numero($importe, 2) ?> €</b></div>
  <div class="kpi"><small><?= $es_investigador ? 'Tus sesiones de cálculo' : 'Sesiones de cálculo' ?></small><b data-contar="<?= $sesiones ?>"><?= $sesiones ?></b></div>
</section>

<div class="dos">
  <section class="panel">
    <h2>Miembros</h2>
    <?php if ($miembros === []): ?><p class="suave">Todavía no hay investigadores en este proyecto.</p><?php endif ?>
    <ul class="miembros">
      <?php foreach ($miembros as $m): ?>
      <li><?= e($m['nombre']) ?>
        <?php if ($gestiona): ?>
        <form method="post" class="en-linea"><?= campo_csrf() ?><input type="hidden" name="accion" value="quitar">
          <input type="hidden" name="investigador" value="<?= e($m['usuario']) ?>"><button class="peligro">Quitar</button></form>
        <?php endif ?>
      </li>
      <?php endforeach ?>
    </ul>

    <?php if ($gestiona): ?>
    <form method="post" class="en-linea">
      <?= campo_csrf() ?>
      <input type="hidden" name="accion" value="anadir">
      <?php if ($error !== ''): ?><p class="error"><?= e($error) ?></p><?php endif ?>
      <select name="investigador">
        <?php foreach ($investigadores as $i): ?>
          <?php if (!in_array($i['usuario'], $en_proyecto, true)): ?>
          <option value="<?= e($i['usuario']) ?>"><?= e($i['nombre']) ?></option>
          <?php endif ?>
        <?php endforeach ?>
      </select>
      <button>Añadir al proyecto</button>
    </form>
    <?php endif ?>
  </section>

  <?php if ($maquinas !== []): ?>
  <section class="panel">
    <h2>Reparto por máquina</h2>
    <ul class="maquinas">
      <?php foreach ($maquinas as $m): ?>
      <li>
        <span class="m-nombre"><?= e($m['maquina']) ?></span>
        <span class="m-val"><?= numero($m['nucleo_horas']) ?> núcleo-horas</span>
        <span class="progreso" style="--w:<?= $mayor > 0 ? round((float) $m['nucleo_horas'] / $mayor * 100) : 0 ?>%"><i></i></span>
      </li>
      <?php endforeach ?>
    </ul>
  </section>
  <?php endif ?>
</div>

<section class="panel">
  <h2><?= $es_investigador ? 'Tu consumo' : 'Consumo por persona' ?></h2>
  <?php if ($consumo === []): ?>
  <p class="suave">Todavía no hay consumo registrado.</p>
  <?php else: ?>
  <div class="tabla-wrap">
  <table class="ordenable">
    <thead>
      <tr><th>Persona</th><th class="num">Núcleo-horas</th><th class="num">Importe</th></tr>
    </thead>
    <tbody>
    <?php foreach ($consumo as $c): ?>
    <tr>
      <td><?= e($c['nombre']) ?></td>
      <td class="num"><?= numero($c['nucleo_horas']) ?></td>
      <td class="num"><?= numero($c['importe'], 2) ?> €</td>
    </tr>
    <?php endforeach ?>
    </tbody>
  </table>
  </div>
  <?php endif ?>
  <p class="total"><strong>Total: <?= numero($nh) ?> núcleo-horas ·
     estimación <?= numero($importe, 2) ?> €</strong> (precios de ejemplo)</p>
</section>
<?php
pie();
