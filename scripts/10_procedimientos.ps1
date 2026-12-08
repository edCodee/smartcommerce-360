#requires -Version 7
<#
  Fase 6 - Procedimientos almacenados parametrizados (esquema rpt del DW).
  Instala sql/procedimientos/01 a 03, los valida contra el DW (04_validar_procedimientos.sql)
  y obtiene ejemplos de resultados para la documentación.
  Uso: pwsh scripts/10_procedimientos.ps1
  Evidencia: evidencias/fase6/procedimientos.txt
#>
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '_comun.ps1')
$raiz  = Get-Sc360Raiz
$cfg   = Get-Sc360Config
$db    = $cfg['SQL_DB_DW']
$dir   = Join-Path $raiz 'sql\procedimientos'
$evDir = Join-Path $raiz 'evidencias\fase6'
New-Item -ItemType Directory -Path $evDir -Force | Out-Null

Write-Host '[1/3] Instalando procedimientos...' -ForegroundColor Cyan
foreach ($f in '01_usp_ventas_por_rango.sql', '02_usp_ranking_productos.sql', '03_usp_comportamiento_clientes.sql') {
    Invoke-Sc360Sql -Archivo (Join-Path $dir $f) -Variables @{ DB = $db } | Out-Null
    Write-Host "      $f"
}
if ([int](Get-Sc360SqlValor -Base $db -Consulta 'SELECT COUNT(*) FROM dw.Fact_Ventas') -eq 0) { throw 'El DW está vacío: ejecutar primero pwsh scripts/09_ssis.ps1' }

Write-Host '[2/3] Validando contra el DW...' -ForegroundColor Cyan
$pruebas = @(Invoke-Sc360Sql -Archivo (Join-Path $dir '04_validar_procedimientos.sql') -Variables @{ DB = $db } | Where-Object { $_ -match '\|' } | ForEach-Object {
    $c = $_.Split('|'); [pscustomobject]@{ Prueba = $c[0]; Esperado = $c[1]; Obtenido = $c[2]; Estado = $(if ($c[1] -eq $c[2]) { 'OK' } else { 'FALLA' }) }
})
$ok = $pruebas.Count -gt 0 -and -not ($pruebas | Where-Object Estado -ne 'OK')

Write-Host '[3/3] Ejemplos de resultados...' -ForegroundColor Cyan
$rango = @(Get-Sc360SqlTabla -Base $db -Consulta 'SELECT CONVERT(char(10), MIN(f.fecha), 23) AS Ini, CONVERT(char(10), MAX(f.fecha), 23) AS Fin FROM dw.Fact_Ventas v JOIN dw.Dim_Fecha f ON f.sk_fecha = v.sk_fecha')[0]
$mesIni = ([datetime]$rango.Ini).AddMonths(3).ToString('yyyy-MM-01')
$mesFin = ([datetime]$mesIni).AddMonths(1).AddDays(-1).ToString('yyyy-MM-dd')
$ej = [ordered]@{
    VentasPorMes     = @(Get-Sc360SqlTabla -Base $db -Consulta "EXEC rpt.usp_ventas_por_rango @fecha_inicio = '$($rango.Ini)', @fecha_fin = '$($rango.Fin)', @agrupacion = 'MES'")
    TopIngresos      = @(Get-Sc360SqlTabla -Base $db -Consulta "EXEC rpt.usp_ranking_productos @fecha_inicio = '$($rango.Ini)', @fecha_fin = '$($rango.Fin)', @criterio = 'INGRESOS', @top = 5")
    TopUnidades      = @(Get-Sc360SqlTabla -Base $db -Consulta "EXEC rpt.usp_ranking_productos @fecha_inicio = '$($rango.Ini)', @fecha_fin = '$($rango.Fin)', @criterio = 'UNIDADES', @top = 5")
    ClientesMes      = @(Get-Sc360SqlTabla -Base $db -Consulta "EXEC rpt.usp_comportamiento_clientes @fecha_inicio = '$mesIni', @fecha_fin = '$mesFin', @orden = 'GASTO', @top = 5")
}
$w = 240
$txt = @(
    "=== PROCEDIMIENTOS ALMACENADOS - $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') ===",
    "DW: $($cfg['SQL_SERVER'])/$db | Rango de ventas: $($rango.Ini) a $($rango.Fin) | Mes de ejemplo: $mesIni a $mesFin",
    '', '--- PRUEBAS ---', ($pruebas | Format-Table -AutoSize | Out-String -Width $w).Trim(),
    '', '--- rpt.usp_ventas_por_rango (MES) ---', ($ej.VentasPorMes | Format-Table -AutoSize | Out-String -Width $w).Trim(),
    '', '--- rpt.usp_ranking_productos (INGRESOS, top 5) ---', ($ej.TopIngresos | Format-Table -AutoSize | Out-String -Width $w).Trim(),
    '', '--- rpt.usp_ranking_productos (UNIDADES, top 5) ---', ($ej.TopUnidades | Format-Table -AutoSize | Out-String -Width $w).Trim(),
    '', '--- rpt.usp_comportamiento_clientes (GASTO, top 5 del mes) ---', ($ej.ClientesMes | Format-Table -AutoSize | Out-String -Width $w).Trim(),
    '', "RESULTADO: $(if ($ok) { 'TODO OK' } else { 'HAY FALLAS' })"
)
($txt -join "`n") | Set-Content -LiteralPath (Join-Path $evDir 'procedimientos.txt') -Encoding utf8NoBOM
Write-Host ($txt -join "`n")

[pscustomobject]@{ Ok = $ok; Pruebas = $pruebas; Ejemplos = $ej; Rango = $rango; MesIni = $mesIni; MesFin = $mesFin }
if (-not $ok) { exit 1 }
