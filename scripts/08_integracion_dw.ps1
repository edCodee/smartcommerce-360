#requires -Version 7
<#
  Fase 5 - Integración del DW que orquesta SSIS (esquema etl).
  Instala sql/dw/09_etl_integracion.sql. Con -Probar simula el paquete SSIS desde SQL dos veces
  (carga inicial y reejecución), verifica con sql/dw/10_verificar_carga.sql y deja el DW vacío
  para que la carga oficial la haga SSIS. -Probar vacía el DW al empezar y al terminar.
  Uso: pwsh scripts/08_integracion_dw.ps1 [-Probar]
  Evidencia: evidencias/fase5/prueba_integracion_sql.txt
#>
param([switch]$Probar)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '_comun.ps1')
$raiz  = Get-Sc360Raiz
$cfg   = Get-Sc360Config
$db    = $cfg['SQL_DB_DW']; $stg = $cfg['SQL_DB_STAGING']; $op = $cfg['SQL_DB_OPERACIONAL']
$evDir = Join-Path $raiz 'evidencias\fase5'
New-Item -ItemType Directory -Path $evDir -Force | Out-Null

Write-Host '[1/3] Objetos de integración (esquema etl)...' -ForegroundColor Cyan
Invoke-Sc360Sql -Archivo (Join-Path $raiz 'sql\dw\09_etl_integracion.sql') -Variables @{ DB = $db; STG = $stg } | Out-Host
if (-not $Probar) { Write-Host 'Integración instalada.' -ForegroundColor Green; return }

$fuente = (Get-Content -LiteralPath (Join-Path $raiz 'sql\ssis\01_fuente_operacional.sql') | Where-Object { $_.Trim() -and $_ -notmatch '^\s*--' }) -join ' '
$columnas = 'id_detalle, id_venta, id_cliente, id_sucursal, fecha, id_producto, cantidad, precio_unitario, descuento, costo_unitario'
Invoke-Sc360Sql -Base $db -Consulta 'EXEC etl.usp_reiniciar_dw @confirmar = 1' | Out-Null

$corridas = for ($i = 1; $i -le 2; $i++) {
    Write-Host "[2/3] Simulación del paquete SSIS desde SQL, ejecución $i de 2..." -ForegroundColor Cyan
    Invoke-Sc360Sql -Base $db -Consulta "EXEC etl.usp_iniciar_ejecucion @proceso = 'PRUEBA_SQL'" | Out-Null
    Invoke-Sc360Sql -Base $op -Consulta "INSERT INTO [$db].etl.ventas_sqlserver ($columnas) $fuente" | Out-Null
    foreach ($p in 'etl.usp_cargar_dimensiones', 'etl.usp_cargar_ventas', 'etl.usp_cargar_tendencias_inventario', 'etl.usp_finalizar_ejecucion') {
        Invoke-Sc360Sql -Base $db -Consulta "EXEC $p" | Out-Null
    }
    $ej = @(Get-Sc360SqlTabla -Base $db -Consulta 'SELECT TOP (1) id_ejecucion AS Id, tipo_carga AS Tipo, estado AS Estado, mensaje AS Mensaje FROM ctl.Ejecucion_ETL ORDER BY id_ejecucion DESC')[0]
    $ctrl = @(Get-Sc360SqlTabla -Base $db -Consulta "SELECT fuente AS Fuente, destino AS Destino, extraidos AS Extraidos, duplicados AS Duplicados, corregidos AS Corregidos, rechazados AS Rechazados, validos AS Validos, insertados AS Insertados, actualizados AS Actualizados, sin_cambios AS SinCambios, cargados AS Cargados FROM ctl.Control_Carga WHERE id_ejecucion = $($ej.Id) ORDER BY destino, fuente")
    $fv = @($ctrl | Where-Object Destino -eq 'dw.Fact_Ventas')
    $verif = @(Invoke-Sc360Sql -Archivo (Join-Path $raiz 'sql\dw\10_verificar_carga.sql') -Variables @{ DB = $db; STG = $stg; OP = $op } | Where-Object { $_ -match '\|' } | ForEach-Object {
        $c = $_.Split('|'); [pscustomobject]@{ Prueba = $c[0]; Esperado = $c[1]; Obtenido = $c[2]; Estado = $(if ($c[1] -eq $c[2]) { 'OK' } else { 'FALLA' }) }
    })
    [pscustomobject]@{
        Corrida = $i; Ejecucion = $ej.Id; Tipo = $ej.Tipo; Estado = $ej.Estado
        VentasInsertadas = ($fv | Measure-Object Insertados -Sum).Sum; VentasActualizadas = ($fv | Measure-Object Actualizados -Sum).Sum; VentasSinCambios = ($fv | Measure-Object SinCambios -Sum).Sum
        Control = $ctrl; Verificacion = $verif; Mensaje = $ej.Mensaje
    }
}

function P([string]$prueba, $esperado, $obtenido) { [pscustomobject]@{ Prueba = $prueba; Esperado = "$esperado"; Obtenido = "$obtenido"; Estado = $(if ("$esperado" -eq "$obtenido") { 'OK' } else { 'FALLA' }) } }
$pruebas = [System.Collections.Generic.List[object]]::new()
foreach ($v in $corridas[0].Verificacion) { $pruebas.Add((P "Carga inicial: $($v.Prueba)" $v.Esperado $v.Obtenido)) }
$pruebas.Add((P 'Carga inicial: tipo de carga' 'INICIAL' $corridas[0].Tipo))
$pruebas.Add((P 'Reejecución: tipo de carga' 'INCREMENTAL' $corridas[1].Tipo))
$pruebas.Add((P 'Reejecución: líneas de venta insertadas' 0 $corridas[1].VentasInsertadas))
$pruebas.Add((P 'Reejecución: líneas sin cambios = total cargado' $corridas[0].VentasInsertadas $corridas[1].VentasSinCambios))
foreach ($v in $corridas[1].Verificacion) { $pruebas.Add((P "Reejecución: $($v.Prueba)" $v.Esperado $v.Obtenido)) }
$ok = -not ($pruebas | Where-Object Estado -ne 'OK')

Write-Host '[3/3] Dejando el DW vacío para la carga inicial con SSIS...' -ForegroundColor Cyan
Invoke-Sc360Sql -Base $db -Consulta 'EXEC etl.usp_reiniciar_dw @confirmar = 1' | Out-Null

$w = 220
$txt = @(
    "=== PRUEBA DE INTEGRACION DEL DW (simulación del paquete SSIS desde SQL) - $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') ===",
    '', '--- EJECUCIONES ---', ($corridas | Format-Table Corrida, Ejecucion, Tipo, Estado, VentasInsertadas, VentasActualizadas, VentasSinCambios -AutoSize | Out-String -Width $w).Trim(),
    '', '--- CONTROL DE CARGA (carga inicial) ---', ($corridas[0].Control | Format-Table -AutoSize | Out-String -Width $w).Trim(),
    '', '--- CONTROL DE CARGA (reejecución) ---', ($corridas[1].Control | Format-Table -AutoSize | Out-String -Width $w).Trim(),
    '', '--- PRUEBAS ---', ($pruebas | Format-Table -AutoSize | Out-String -Width $w).Trim(),
    '', 'El DW quedó vacío para la carga inicial con SSIS.',
    '', "RESULTADO: $(if ($ok) { 'TODO OK' } else { 'HAY FALLAS' })"
)
($txt -join "`n") | Set-Content -LiteralPath (Join-Path $evDir 'prueba_integracion_sql.txt') -Encoding utf8NoBOM
Write-Host ($txt -join "`n")

[pscustomobject]@{ Ok = $ok; Corridas = $corridas; Pruebas = $pruebas }
if (-not $ok) { exit 1 }
