<?php
// Estado de la conexión del panel con su base (BIFI_DB). Solo para el CESAR (P1 y "qué IP ve el gestor").
declare(strict_types=1);

require __DIR__ . '/../comun/arranque.php';

$u = exigir_perfil(['cesar']);

// Si la base no responde, bd() ya enseña el 503 general y deja el motivo en el registro (B7, B8):
// ni siquiera aquí se pinta el mensaje de PDO, que nombra el servidor y el usuario de la base.
$estado = estado_bifi(bd());

$etiquetas = [
    'usuario'           => 'Usuario con el que entra el panel',
    'base'              => 'Base',
    'ip_cliente'        => 'IP del panel que ve el gestor',
    'ip_servidor'       => 'IP del gestor en esa red',
    'codificacion'      => 'Codificación',
    'colacion'          => 'Colación',
    'statement_timeout' => 'statement_timeout',
    'limite_conexiones' => 'Límite de conexiones del usuario',
];

cabecera('Estado de la base', $u);
?>
<p class="estado-ok"><span class="punto"></span> Conectado a <strong><?= e((string) $estado['base']) ?></strong> como <strong><?= e((string) $estado['usuario']) ?></strong></p>
<div class="tabla-wrap">
<table class="claves">
  <?php foreach ($etiquetas as $campo => $texto): ?>
  <tr><th><?= e($texto) ?></th><td><?= e((string) $estado[$campo]) ?></td></tr>
  <?php endforeach ?>
</table>
</div>
<?php
pie();

