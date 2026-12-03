<?php
// Funciones generales del panel: salida segura, redirecciones y los valores fijos (perfiles, tarifas).
declare(strict_types=1);

const PERFILES = [
    'investigador' => 'Investigador',
    'responsable'  => 'Responsable de proyecto',
    'cesar'        => 'Administración del CESAR',
];

const TARIFAS = [
    'academica' => 'Académica',
    'empresa'   => 'Empresa',
];

// Los precios por núcleo-hora de cada tarifa están en la vista negocio.consumo (db/04_bifi.sh): el
// importe lo calcula la base, no PHP.

/**
 * Función propia (P8): un número como se escribe en España (1.234,5). La usan index.php y proyecto.php
 * para las núcleo-horas y los importes. Devuelve solo cifras, comas y puntos: no hace falta escaparla.
 */
function numero(float|string $valor, int $decimales = 1): string
{
    return number_format((float) $valor, $decimales, ',', '.');
}

/**
 * (A9) Escapa un texto para meterlo en HTML. Todo lo que viene del usuario o de la base pasa por aquí.
 * - ENT_QUOTES: escapa también ' y ", así vale dentro de atributos value="..." o value='...'.
 * - ENT_SUBSTITUTE: si llega UTF-8 roto, cambia los bytes malos por � en vez de devolver una cadena vacía.
 * Lo que sale: < > & " ' convertidos en &lt; &gt; &amp; &quot; &#039;. El navegador los pinta como texto.
 */
function e(?string $texto): string
{
    return htmlspecialchars($texto ?? '', ENT_QUOTES | ENT_SUBSTITUTE, 'UTF-8');
}

function redirigir(string $url): never
{
    header("Location: $url");
    exit;
}
