#requires -Version 7
<#
  Fase 3 - Verifica el ETL de KNIME a partir de control_calidad y exporta los CSV procesados.
  El workflow se ejecuta en KNIME (Execute all). KNIME dejó de distribuir el Batch Executor desde la 5.9.
  1) Verifica la última ejecución contra fuentes independientes (API de Odoo y filas de los CSV)
  2) Verifica la reejecución: las dos últimas ejecuciones registran métricas idénticas
  3) Exporta los CSV procesados (datos/procesados) y los rechazados y duplicados (datos/rechazados)
  Uso: pwsh scripts/06_verificar_etl_knime.ps1 [-SinExportar]
  Evidencia: evidencias/fase3/verificacion_etl_knime.txt y control_calidad.csv
#>
param([switch]$SinExportar)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '_comun.ps1')
$raiz  = Get-Sc360Raiz
$cfg   = Get-Sc360Config
$db    = $cfg['SQL_DB_STAGING']
$evDir = Join-Path $raiz 'evidencias\fase3'
New-Item -ItemType Directory -Path $evDir -Force | Out-Null

function ControlDe([string]$ejecucion) {
    @(Invoke-Sc360Sql -Base $db -Consulta "SELECT CONCAT(fuente, '|', extraidos, '|', duplicados, '|', corregidos, '|', rechazados, '|', validos, '|', cargados, '|', CONVERT(varchar(19), fecha_registro, 120)) FROM stg.control_calidad WHERE id_ejecucion = '$ejecucion' ORDER BY fuente" |
        Where-Object { $_.Trim() } | ForEach-Object {
            $c = $_.Split('|')
            [pscustomobject]@{ Fuente = $c[0]; Extraidos = [int]$c[1]; Duplicados = [int]$c[2]; Corregidos = [int]$c[3]; Rechazados = [int]$c[4]; Validos = [int]$c[5]; Cargados = [int]$c[6]; Fecha = $c[7] }
        })
}
$ejecuciones = @(Invoke-Sc360Sql -Base $db -Consulta 'SELECT TOP (2) id_ejecucion FROM stg.control_calidad GROUP BY id_ejecucion ORDER BY MAX(id_control) DESC' | ForEach-Object { $_.Trim() } | Where-Object { $_ })
if (-not $ejecuciones) { throw 'No hay ejecuciones registradas en stg.control_calidad. Ejecuta el workflow en KNIME.' }
$ultima = ControlDe $ejecuciones[0]
$conteos = [ordered]@{}
Invoke-Sc360Sql -Base $db -Consulta "SELECT CONCAT(tabla, '|', registros) FROM stg.v_conteos ORDER BY tabla" | Where-Object { $_.Trim() } | ForEach-Object { $c = $_.Split('|'); $conteos[$c[0]] = [int]$c[1] }

# Fuentes independientes
$odoo = Connect-Sc360Odoo
$independiente = @{}
foreach ($e in 'clientes', 'categorias', 'productos', 'sucursales', 'inventario', 'ventas', 'detalles') {
    $independiente["odoo_$e"] = [int](Invoke-RestMethod -Uri "$($odoo.Base)/smartcommerce/api/${e}?offset=0&limit=1" -WebSession $odoo.Sesion).total
}
$independiente['ventas_historicas.csv'] = @(Import-Csv -LiteralPath (Join-Path $raiz 'fuentes\generados\ventas_historicas.csv') -Encoding utf8).Count
$independiente['tendencias.csv']        = @(Import-Csv -LiteralPath (Join-Path $raiz 'fuentes\generados\tendencias.csv') -Encoding utf8).Count
function TablaDe([string]$f) { switch ($f) { 'ventas_historicas.csv' { 'csv_ventas_historicas' } 'tendencias.csv' { 'csv_tendencias' } default { $f } } }

# Pruebas
function P([string]$prueba, $esperado, $obtenido) { [pscustomobject]@{ Prueba = $prueba; Esperado = "$esperado"; Obtenido = "$obtenido"; Estado = $(if ("$esperado" -eq "$obtenido") { 'OK' } else { 'FALLA' }) } }
$pruebas = [System.Collections.Generic.List[object]]::new()
$pruebas.Add((P 'Fuentes registradas en la última ejecución' 9 $ultima.Count))
foreach ($c in $ultima) {
    $pruebas.Add((P "$($c.Fuente): extraídos = fuente original" $independiente[$c.Fuente] $c.Extraidos))
    $pruebas.Add((P "$($c.Fuente): extraídos = válidos + rechazados + duplicados" $c.Extraidos ($c.Validos + $c.Rechazados + $c.Duplicados)))
    $pruebas.Add((P "$($c.Fuente): válidos = registros en staging" $c.Validos $conteos[(TablaDe $c.Fuente)]))
}
$pruebas.Add((P 'Rechazos en staging = suma de rechazados' (($ultima | Measure-Object Rechazados -Sum).Sum) $conteos['rechazos']))
$pruebas.Add((P 'Duplicados en staging = suma de duplicados' (($ultima | Measure-Object Duplicados -Sum).Sum) $conteos['duplicados']))
$base = [ordered]@{ 'ventas_historicas.csv' = '5000/100/400/250/4650'; 'tendencias.csv' = '50/2/4/4/44' }
foreach ($k in $base.Keys) {
    $c = $ultima | Where-Object Fuente -eq $k
    $pruebas.Add((P "${k}: coincide con la línea base de la Fase 2" $base[$k] "$($c.Extraidos)/$($c.Duplicados)/$($c.Corregidos)/$($c.Rechazados)/$($c.Validos)"))
}
$reejecucion = 'No verificada (solo hay una ejecución registrada)'
if ($ejecuciones.Count -ge 2) {
    $anterior = ControlDe $ejecuciones[1]
    $firma = { param($ctrl) ($ctrl | ForEach-Object { "$($_.Fuente)=$($_.Extraidos)/$($_.Duplicados)/$($_.Corregidos)/$($_.Rechazados)/$($_.Validos)/$($_.Cargados)" }) -join ';' }
    $pruebas.Add((P 'Reejecución: las dos últimas ejecuciones tienen métricas idénticas' (& $firma $anterior) (& $firma $ultima)))
    $reejecucion = if ((& $firma $anterior) -eq (& $firma $ultima)) { "$($ejecuciones[1]) y $($ejecuciones[0]): métricas idénticas en las 9 fuentes" } else { "$($ejecuciones[1]) y $($ejecuciones[0]): las métricas NO coinciden" }
} else {
    $pruebas.Add((P 'Reejecución: al menos dos ejecuciones registradas' 2 1))
}
$ok = -not ($pruebas | Where-Object Estado -ne 'OK')

$motivos = @(Invoke-Sc360Sql -Base $db -Consulta "SELECT CONCAT(fuente, '|', motivo, '|', COUNT(*)) FROM stg.rechazos GROUP BY fuente, motivo ORDER BY fuente, motivo" | Where-Object { $_.Trim() } | ForEach-Object { $c = $_.Split('|'); [pscustomobject]@{ Fuente = $c[0]; Motivo = $c[1]; Registros = [int]$c[2] } })

# Exportación
$archivos = @()
if (-not $SinExportar -and $ok) {
    $exportes = [ordered]@{
        'datos\procesados\ventas_historicas_procesado.csv' = "SELECT id_detalle, id_venta, id_cliente, id_producto, id_sucursal, CONVERT(char(10), fecha, 23) AS fecha, cantidad, CONVERT(varchar(20), precio_unitario) AS precio_unitario, CONVERT(varchar(20), descuento) AS descuento, CONVERT(varchar(20), costo_unitario) AS costo_unitario, CAST(registro_corregido AS int) AS registro_corregido FROM stg.csv_ventas_historicas ORDER BY id_detalle"
        'datos\procesados\tendencias_procesado.csv'        = "SELECT id_tendencia, id_producto, CONVERT(char(10), fecha, 23) AS fecha, CONVERT(varchar(20), factor_tendencia) AS factor_tendencia, justificacion, CAST(registro_corregido AS int) AS registro_corregido FROM stg.csv_tendencias ORDER BY id_tendencia"
        'datos\rechazados\rechazos.csv'                    = "SELECT fuente, clave_negocio, motivo, datos_originales FROM stg.rechazos ORDER BY fuente, clave_negocio"
        'datos\rechazados\duplicados.csv'                  = "SELECT fuente, clave_negocio, datos_originales FROM stg.duplicados ORDER BY fuente, clave_negocio"
    }
    foreach ($rel in $exportes.Keys) {
        $ruta = Join-Path $raiz $rel
        New-Item -ItemType Directory -Path (Split-Path -Parent $ruta) -Force | Out-Null
        $filas = @(Get-Sc360SqlTabla -Base $db -Consulta $exportes[$rel])
        $filas | Export-Csv -LiteralPath $ruta -NoTypeInformation -Encoding utf8BOM -UseQuotes AsNeeded
        $archivos += [pscustomobject]@{ Archivo = ($rel -replace '\\', '/'); Registros = $filas.Count }
    }
    foreach ($d in 'datos\procesados', 'datos\rechazados') { $gk = Join-Path $raiz "$d\.gitkeep"; if (Test-Path $gk) { Remove-Item $gk } }
    @(Get-Sc360SqlTabla -Base $db -Consulta "SELECT id_ejecucion, fuente, extraidos, duplicados, corregidos, rechazados, validos, cargados, CONVERT(varchar(19), fecha_registro, 120) AS fecha_registro FROM stg.control_calidad ORDER BY id_control") |
        Export-Csv -LiteralPath (Join-Path $evDir 'control_calidad.csv') -NoTypeInformation -Encoding utf8BOM -UseQuotes AsNeeded
}

# Evidencia
$w = 220
$txt = @(
    "=== VERIFICACION DEL ETL DE KNIME - $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') ===",
    "Staging: $($cfg['SQL_SERVER'])/$db | Última ejecución: $($ejecuciones[0]) | Reejecución: $reejecucion",
    '', '--- CONTROL DE CALIDAD (ultima ejecucion) ---', ($ultima | Format-Table Fuente, Extraidos, Duplicados, Corregidos, Rechazados, Validos, Cargados, Fecha -AutoSize | Out-String -Width $w).Trim(),
    '', '--- RECHAZOS POR MOTIVO ---', ($motivos | Format-Table -AutoSize | Out-String -Width $w).Trim(),
    '', '--- PRUEBAS ---', ($pruebas | Format-Table -AutoSize | Out-String -Width $w).Trim()
)
if ($archivos) { $txt += @('', '--- ARCHIVOS EXPORTADOS ---', ($archivos | Format-Table -AutoSize | Out-String -Width $w).Trim()) }
$txt += @('', "RESULTADO: $(if ($ok) { 'TODO OK' } else { 'HAY FALLAS' })")
($txt -join "`n") | Set-Content -LiteralPath (Join-Path $evDir 'verificacion_etl_knime.txt') -Encoding utf8NoBOM
Write-Host ($txt -join "`n")

[pscustomobject]@{ Ok = $ok; Ejecuciones = $ejecuciones; Reejecucion = $reejecucion; Control = $ultima; Pruebas = $pruebas; Motivos = $motivos; Archivos = $archivos }
if (-not $ok) { exit 1 }
