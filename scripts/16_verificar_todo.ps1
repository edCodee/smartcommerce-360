#requires -Version 7
<#
  Fase 11 - Verificación integral de extremo a extremo.
  Recorre la solución completa sin reconstruir bases ni reentrenar el modelo:
  Odoo -> cadena de datos (operacional, staging, DW, K-Means) -> KNIME -> SSIS -> procedimientos
  -> actualización de extremo a extremo (venta de prueba que se agrega y se revierte) -> API -> Flutter.
  Uso: pwsh scripts/16_verificar_todo.ps1 [-OmitirFlutter]
  Evidencia: evidencias/fase11/verificacion_integral.txt y evidencias/fase11/integral/*.log
  Requisitos: Docker Desktop abierto; el puerto API_PORT libre (si la API está abierta, se detiene).
#>
param([switch]$OmitirFlutter)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '_comun.ps1')
$raiz   = Get-Sc360Raiz
$cfg    = Get-Sc360Config
$dbDw   = $cfg['SQL_DB_DW']
$dbStg  = $cfg['SQL_DB_STAGING']
$dbOp   = $cfg['SQL_DB_OPERACIONAL']
$puerto = [int]($cfg['API_PORT'] ?? '8000')
$evDir  = Join-Path $raiz 'evidencias\fase11'
$logDir = Join-Path $evDir 'integral'
New-Item -ItemType Directory -Path $logDir -Force | Out-Null
$etapas    = [System.Collections.Generic.List[object]]::new()
$controles = [System.Collections.Generic.List[object]]::new()
$total = [System.Diagnostics.Stopwatch]::StartNew()

function Etapa([string]$nombre, [string]$archivo, [string]$script, [string[]]$argumentos = @()) {
    Write-Host "[$($etapas.Count + 1)] $nombre..." -ForegroundColor Cyan
    $sw = [System.Diagnostics.Stopwatch]::StartNew()
    $salida = & pwsh -NoProfile -File (Join-Path $PSScriptRoot $script) @argumentos *>&1
    $codigo = $LASTEXITCODE
    $sw.Stop()
    $texto = ($salida | ForEach-Object { "$_" }) -join "`n"
    $rutaLog = Join-Path $logDir ('{0:00}_{1}.log' -f ($etapas.Count + 1), $archivo)
    Set-Content -LiteralPath $rutaLog -Value $texto -Encoding utf8NoBOM
    $fallaTexto = $texto -cmatch '(?m)\bFALLA\s*$|HAY FALLAS'
    $estado = if ($codigo -eq 0 -and -not $fallaTexto) { 'OK' } else { 'FALLA' }
    $etapas.Add([pscustomobject]@{ N = $etapas.Count + 1; Etapa = $nombre; Estado = $estado; Segundos = [math]::Round($sw.Elapsed.TotalSeconds, 1); Log = "integral/$(Split-Path $rutaLog -Leaf)" })
    Write-Host "      $estado ($([math]::Round($sw.Elapsed.TotalSeconds, 1)) s)" -ForegroundColor $(if ($estado -eq 'OK') { 'Green' } else { 'Yellow' })
    $estado -eq 'OK'
}
function Control([string]$grupo, [string]$control, $esperado, $obtenido) {
    $controles.Add([pscustomobject]@{ Grupo = $grupo; Control = $control; Esperado = "$esperado"; Obtenido = "$obtenido"; Estado = $(if ("$esperado" -eq "$obtenido") { 'OK' } else { 'FALLA' }) })
}
function V([string]$base, [string]$consulta) { try { Get-Sc360SqlValor -Base $base -Consulta $consulta } catch { "ERROR: $($_.Exception.Message)" } }
function N2($v) { try { '{0:N2}' -f [decimal]$v } catch { "$v" } }

# 1. Odoo
$estadoOdoo = (docker ps --filter 'name=sc360-odoo' --format '{{.Status}}' 2>$null)
if (-not $estadoOdoo) { [void](Etapa 'Odoo: levantar contenedores' 'odoo_levantar' '01_odoo_levantar.ps1') }
[void](Etapa 'Odoo: API del módulo SmartCommerce 360' 'odoo_api' '02_verificar_api_odoo.ps1')

# 2. Cadena de datos (consultas directas)
Write-Host "[$($etapas.Count + 1)] Cadena de datos (consultas directas)..." -ForegroundColor Cyan
$sw = [System.Diagnostics.Stopwatch]::StartNew()
Control 'Operacional' 'Filas por tabla (ventas, detalles)' '2000,6000' (V $dbOp 'SELECT STRING_AGG(CAST(n AS varchar(20)), '','') WITHIN GROUP (ORDER BY n) FROM (SELECT SUM(p.rows) AS n FROM sys.tables t JOIN sys.partitions p ON p.object_id = t.object_id AND p.index_id IN (0, 1) GROUP BY t.object_id) x')
foreach ($s in @(
    @('stg.csv_ventas_historicas', 4650), @('stg.csv_tendencias', 44), @('stg.odoo_clientes', 500), @('stg.odoo_productos', 100)
    @('stg.odoo_ventas', 3000), @('stg.odoo_detalles', 9000), @('stg.rechazos', 254), @('stg.duplicados', 102)
)) { Control 'Staging' "Filas de $($s[0])" $s[1] (V $dbStg "SELECT COUNT(*) FROM $($s[0])") }
foreach ($s in @(
    @('bi.Cliente', 500), @('bi.Producto', 100), @('bi.Sucursal', 4), @('bi.Fecha', 1095), @('bi.Ventas', 19650), @('bi.Tendencias', 44), @('bi.Inventario', 400)
)) { Control 'Data Warehouse' "Filas de $($s[0])" $s[1] (V $dbDw "SELECT COUNT(*) FROM $($s[0])") }
Control 'Data Warehouse' 'Líneas de venta de Odoo' 9000 (V $dbDw "SELECT COUNT(*) FROM bi.Ventas WHERE IdVenta LIKE 'ODOO-%'")
Control 'Data Warehouse' 'Líneas de venta de SQL Server' 6000 (V $dbDw "SELECT COUNT(*) FROM bi.Ventas WHERE IdVenta LIKE 'SQLSERVER-%'")
Control 'Data Warehouse' 'Líneas de venta del CSV histórico' 4650 (V $dbDw "SELECT COUNT(*) FROM bi.Ventas WHERE IdVenta LIKE 'CSV-%'")
Control 'Data Warehouse' 'Ventas distintas' 9650 (V $dbDw 'SELECT COUNT(DISTINCT IdVenta) FROM bi.Ventas')
Control 'Data Warehouse' 'Ingresos netos' '39,246,958.88' (N2 (V $dbDw 'SELECT CAST(SUM(TotalNeto) AS decimal(18,2)) FROM bi.Ventas'))
Control 'Data Warehouse' 'Margen comercial' '11,672,936.93' (N2 (V $dbDw 'SELECT CAST(SUM(MargenComercial) AS decimal(18,2)) FROM bi.Ventas'))
Control 'K-Means' 'Modelo vigente: k y clientes' '3 500' (V $dbDw "SELECT CONCAT(k, ' ', n_clientes) FROM ml.vw_modelo_vigente")
Control 'K-Means' 'Clientes segmentados' 500 (V $dbDw 'SELECT COUNT(*) FROM ml.vw_segmentacion_vigente')
$sw.Stop()
$fallasCadena = @($controles | Where-Object Estado -ne 'OK').Count
$etapas.Add([pscustomobject]@{ N = $etapas.Count + 1; Etapa = "Cadena de datos ($($controles.Count) controles)"; Estado = $(if ($fallasCadena) { 'FALLA' } else { 'OK' }); Segundos = [math]::Round($sw.Elapsed.TotalSeconds, 1); Log = 'verificacion_integral.txt' })
Write-Host "      $(if ($fallasCadena) { "FALLA ($fallasCadena controles)" } else { 'OK' })" -ForegroundColor $(if ($fallasCadena) { 'Yellow' } else { 'Green' })

# 3 a 5. KNIME, SSIS y procedimientos
[void](Etapa 'KNIME: última ejecución contra Odoo y los CSV' 'knime' '06_verificar_etl_knime.ps1')
[void](Etapa 'SSIS: ejecución incremental del paquete' 'ssis' '09_ssis.ps1' @('-Ejecuciones', '1'))
[void](Etapa 'Procedimientos almacenados rpt' 'procedimientos' '10_procedimientos.ps1')

# 6. Actualización de extremo a extremo (la reversión se ejecuta siempre)
$agregada = $false
try {
    $agregada = Etapa 'Extremo a extremo: agregar venta de prueba y cargar con SSIS' 'demo_agregar' '11_demo_actualizacion.ps1' @('-Agregar')
    Control 'Extremo a extremo' 'DW con la venta de prueba: ventas e ingresos' '9651 39,253,379.93' "$(V $dbDw 'SELECT COUNT(DISTINCT IdVenta) FROM bi.Ventas') $(N2 (V $dbDw 'SELECT CAST(SUM(TotalNeto) AS decimal(18,2)) FROM bi.Ventas'))"
} finally {
    [void](Etapa 'Extremo a extremo: revertir la venta de prueba' 'demo_revertir' '11_demo_actualizacion.ps1' @('-Revertir'))
    Control 'Extremo a extremo' 'DW después de revertir: ventas e ingresos' '9650 39,246,958.88' "$(V $dbDw 'SELECT COUNT(DISTINCT IdVenta) FROM bi.Ventas') $(N2 (V $dbDw 'SELECT CAST(SUM(TotalNeto) AS decimal(18,2)) FROM bi.Ventas'))"
}

# 7. API (se libera el puerto si una API anterior quedó abierta)
$apiDetenida = $false
foreach ($l in @(Get-NetTCPConnection -LocalPort $puerto -State Listen -ErrorAction SilentlyContinue)) {
    $p = Get-Process -Id $l.OwningProcess -ErrorAction SilentlyContinue
    if ($p -and $p.ProcessName -like 'python*') { Stop-Process -Id $p.Id -Force; $apiDetenida = $true }
}
if ($apiDetenida) { Write-Host "      La API abierta en el puerto $puerto se detuvo para la prueba (vuelve a iniciarla con: pwsh scripts/13_api.ps1 -Iniciar)" -ForegroundColor Yellow; Start-Sleep -Seconds 2 }
[void](Etapa 'API REST: servicios, errores y seguridad' 'api' '13_api.ps1')

# 8. Flutter
if (-not $OmitirFlutter) { [void](Etapa 'Flutter: análisis, pruebas y compilación' 'flutter' '14_flutter.ps1') }

$total.Stop()
$fallasEtapas = @($etapas | Where-Object Estado -ne 'OK').Count
$fallasControles = @($controles | Where-Object Estado -ne 'OK').Count
$ok = ($fallasEtapas + $fallasControles) -eq 0
$w = 220
$txt = @(
    "=== VERIFICACION INTEGRAL - $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') ===",
    "Duración total: $([math]::Round($total.Elapsed.TotalMinutes, 1)) min$(if ($apiDetenida) { ' | la API abierta se detuvo para la prueba' })",
    '', '--- ETAPAS ---', ($etapas | Format-Table -AutoSize | Out-String -Width $w).Trim(),
    '', '--- CONTROLES DE DATOS ---', ($controles | Format-Table -AutoSize | Out-String -Width $w).Trim(),
    '', "RESULTADO: $(if ($ok) { 'TODO OK' } else { "HAY FALLAS ($fallasEtapas etapas, $fallasControles controles)" })"
)
($txt -join "`n") | Set-Content -LiteralPath (Join-Path $evDir 'verificacion_integral.txt') -Encoding utf8NoBOM
Write-Host ($txt -join "`n")
[pscustomobject]@{ Ok = $ok; Etapas = $etapas; Controles = $controles; Texto = ($txt -join "`n"); ApiDetenida = $apiDetenida }
if (-not $ok) { exit 1 }
