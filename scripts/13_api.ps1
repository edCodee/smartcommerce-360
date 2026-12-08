#requires -Version 7
<#
  Fase 9 - API REST (FastAPI) sobre el DW y la segmentación K-Means.
  Sin parámetros: prepara api/.venv, sincroniza el login de solo lectura, levanta la API en segundo plano,
  prueba todos los servicios contra el DW (incluidos los errores) y la detiene.
  -Iniciar: levanta la API en primer plano (http://localhost:API_PORT/docs). Ctrl + C para detenerla.
  Uso: pwsh scripts/13_api.ps1 [-Iniciar] [-Reinstalar]
  Evidencia: evidencias/fase9/api.txt, evidencias/fase9/respuestas/*.json y docs/api/openapi.json
#>
param([switch]$Iniciar, [switch]$Reinstalar)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '_comun.ps1')
$raiz   = Get-Sc360Raiz
$cfg    = Get-Sc360Config
$db     = $cfg['SQL_DB_DW']
$usr    = $cfg['SQL_API_USER']
$puerto = [int]($cfg['API_PORT'] ?? '8000')
foreach ($k in 'SQL_API_USER', 'SQL_API_PASSWORD') { if (-not $cfg[$k]) { throw "$k está vacío en .env (ejecutar pwsh scripts/00_preparar_entorno.ps1)" } }
$api   = Join-Path $raiz 'api'
$venv  = Join-Path $api '.venv'
$py    = Join-Path $venv 'Scripts\python.exe'
$evDir = Join-Path $raiz 'evidencias\fase9'
$resp  = Join-Path $evDir 'respuestas'
New-Item -ItemType Directory -Path $resp -Force | Out-Null

Write-Host '[1/4] Entorno de Python...' -ForegroundColor Cyan
if ($Reinstalar -and (Test-Path $venv)) { Remove-Item -LiteralPath $venv -Recurse -Force }
if (-not (Test-Path $py)) { & py -3.13 -m venv $venv; if ($LASTEXITCODE -ne 0) { throw 'No se pudo crear el entorno virtual con Python 3.13' } }
& $py -m pip install --upgrade pip --quiet --disable-pip-version-check
& $py -m pip install -r (Join-Path $api 'requirements.txt') --quiet --disable-pip-version-check
if ($LASTEXITCODE -ne 0) { throw 'pip install falló' }
& $py -m pip freeze --disable-pip-version-check | Set-Content -LiteralPath (Join-Path $api 'requirements-lock.txt') -Encoding utf8NoBOM
$versiones = (& $py -c "import sys, fastapi, uvicorn, pyodbc; print(f'Python {sys.version.split()[0]} | FastAPI {fastapi.__version__} | uvicorn {uvicorn.__version__} | pyodbc {pyodbc.version}')" | Out-String).Trim()
Write-Host "      $versiones"

Write-Host '[2/4] Login de solo lectura de la API...' -ForegroundColor Cyan
$env:SC360_API_PASSWORD = $cfg['SQL_API_PASSWORD']
try { Invoke-Sc360Sql -Archivo (Join-Path $raiz 'sql\api\01_seguridad_api.sql') -Variables @{ DB = $db; API_USER = $usr } | Out-Null }
finally { Remove-Item Env:SC360_API_PASSWORD -ErrorAction SilentlyContinue }

if ($Iniciar) {
    Write-Host "API en http://localhost:$puerto/docs  (emulador Android: http://10.0.2.2:$puerto). Ctrl + C para detener." -ForegroundColor Green
    Push-Location $api
    try { & $py 'ejecutar.py' } finally { Pop-Location }
    return
}

$destino = if ($cfg['SQL_SERVER'] -match '\\') { "tcp:$($cfg['SQL_SERVER'])" } else { "tcp:$($cfg['SQL_SERVER']),1433" }
function SqlApi([string]$q) {
    $a = @('-S', $destino, '-U', $usr, '-d', $db, '-b', '-W', '-h', '-1', '-Q', "SET NOCOUNT ON; $q")
    if ($script:Sc360UsaC) { $a = @('-C') + $a }
    $env:SQLCMDPASSWORD = $cfg['SQL_API_PASSWORD']
    try { $o = & sqlcmd @a 2>&1; $c = $LASTEXITCODE } finally { Remove-Item Env:SQLCMDPASSWORD -ErrorAction SilentlyContinue }
    [pscustomobject]@{ Codigo = $c; Salida = (($o | Out-String).Trim()) }
}

Write-Host '[3/4] Levantando la API en segundo plano...' -ForegroundColor Cyan
$tcp = [System.Net.Sockets.TcpClient]::new()
try { $ocupado = $tcp.ConnectAsync('127.0.0.1', $puerto).Wait(500) -and $tcp.Connected } catch { $ocupado = $false } finally { $tcp.Dispose() }
if ($ocupado) { throw "El puerto $puerto está ocupado. Detén el proceso que lo usa o cambia API_PORT en .env" }
$proc = Start-Process -FilePath $py -ArgumentList 'ejecutar.py' -WorkingDirectory $api -PassThru -WindowStyle Hidden `
    -RedirectStandardOutput (Join-Path $evDir 'api_servidor.log') -RedirectStandardError (Join-Path $evDir 'api_servidor_errores.log')
$base = "http://127.0.0.1:$puerto/api/v1"
function Llamar([string]$ruta) {
    $r = Invoke-WebRequest -Uri "$base$ruta" -SkipHttpErrorCheck -TimeoutSec 60
    $j = $null; try { $j = $r.Content | ConvertFrom-Json -Depth 30 } catch { }
    [pscustomobject]@{ Estado = [int]$r.StatusCode; Json = $j; Texto = $r.Content }
}
function Guardar([string]$nombre, $r) { ($r.Json | ConvertTo-Json -Depth 30) | Set-Content -LiteralPath (Join-Path $resp "$nombre.json") -Encoding utf8NoBOM }
function P([string]$prueba, $esperado, $obtenido) { [pscustomobject]@{ Prueba = $prueba; Esperado = "$esperado"; Obtenido = "$obtenido"; Estado = $(if ("$esperado" -eq "$obtenido") { 'OK' } else { 'FALLA' }) } }
function N2($v) { '{0:N2}' -f [decimal]$v }

$pruebas = [System.Collections.Generic.List[object]]::new()
try {
    $listo = $false
    for ($i = 0; $i -lt 40 -and -not $listo; $i++) { Start-Sleep -Milliseconds 750; try { $listo = (Invoke-WebRequest -Uri "$base/salud" -SkipHttpErrorCheck -TimeoutSec 5).StatusCode -eq 200 } catch { } }
    if (-not $listo) { throw "La API no respondió. Revisar evidencias\fase9\api_servidor_errores.log" }

    Write-Host '[4/4] Probando los servicios contra el DW...' -ForegroundColor Cyan
    $kpi    = @(Get-Sc360SqlTabla -Base $db -Consulta 'SELECT CAST(SUM(TotalNeto) AS decimal(18,2)) AS ingresos, SUM(Cantidad) AS unidades, COUNT(DISTINCT sk_cliente) AS clientes, CAST(SUM(MargenComercial) AS decimal(18,2)) AS margen, COUNT(DISTINCT IdVenta) AS ventas FROM bi.Ventas')[0]
    $suc1   = @(Get-Sc360SqlTabla -Base $db -Consulta 'SELECT TOP (1) IdSucursal AS id FROM bi.Sucursal ORDER BY IdSucursal')[0].id
    $kpiS   = @(Get-Sc360SqlTabla -Base $db -Consulta "SELECT CAST(SUM(v.TotalNeto) AS decimal(18,2)) AS ingresos, COUNT(DISTINCT v.IdVenta) AS ventas FROM bi.Ventas v JOIN bi.Sucursal s ON s.sk_sucursal = v.sk_sucursal WHERE s.IdSucursal = '$suc1'")[0]
    $meses  = [int](Get-Sc360SqlValor -Base $db -Consulta 'SELECT COUNT(DISTINCT f.[AñoMes]) FROM bi.Ventas v JOIN bi.Fecha f ON f.sk_fecha = v.sk_fecha')
    $top1   = @(Get-Sc360SqlTabla -Base $db -Consulta 'SELECT TOP (1) p.IdProducto AS id, CAST(SUM(v.TotalNeto) AS decimal(18,2)) AS ingresos FROM bi.Ventas v JOIN bi.Producto p ON p.sk_producto = v.sk_producto GROUP BY p.IdProducto ORDER BY SUM(v.TotalNeto) DESC')[0]
    $maxU   = [int](Get-Sc360SqlValor -Base $db -Consulta 'SELECT TOP (1) SUM(Cantidad) FROM bi.Ventas GROUP BY sk_producto ORDER BY SUM(Cantidad) DESC')
    $modelo = [int](Get-Sc360SqlValor -Base $db -Consulta 'SELECT id_modelo FROM ml.vw_modelo_vigente')
    $cl3    = [int](Get-Sc360SqlValor -Base $db -Consulta 'SELECT COUNT(*) FROM ml.vw_segmentacion_vigente WHERE cluster = 3')
    $cli    = @(Get-Sc360SqlTabla -Base $db -Consulta 'SELECT TOP (1) id_cliente AS id, cluster FROM ml.vw_segmentacion_vigente ORDER BY id_cliente')[0]

    $r = Llamar '/salud'; Guardar 'salud' $r
    $pruebas.Add((P 'GET /salud: HTTP 200 y estado ok' '200 ok' "$($r.Estado) $($r.Json.estado)"))
    $r = Llamar '/catalogos'; Guardar 'catalogos' $r
    $pruebas.Add((P 'GET /catalogos: 4 sucursales y 10 categorías' '4/10' "$(@($r.Json.datos.sucursales).Count)/$(@($r.Json.datos.categorias).Count)"))
    $r = Llamar '/indicadores'; Guardar 'indicadores' $r
    $pruebas.Add((P 'GET /indicadores: ingresos netos = DW' (N2 $kpi.ingresos) (N2 $r.Json.datos.ingresos_netos)))
    $pruebas.Add((P 'GET /indicadores: unidades vendidas = DW' $kpi.unidades $r.Json.datos.unidades_vendidas))
    $pruebas.Add((P 'GET /indicadores: clientes con compras = DW' $kpi.clientes $r.Json.datos.clientes_con_compras))
    $pruebas.Add((P 'GET /indicadores: margen comercial = DW' (N2 $kpi.margen) (N2 $r.Json.datos.margen_comercial)))
    $pruebas.Add((P 'GET /indicadores: cantidad de ventas = DW' $kpi.ventas $r.Json.datos.cantidad_ventas))
    $r = Llamar "/indicadores?id_sucursal=$suc1"
    $pruebas.Add((P "GET /indicadores?id_sucursal=${suc1}: ingresos y ventas = DW" "$(N2 $kpiS.ingresos) $($kpiS.ventas)" "$(N2 $r.Json.datos.ingresos_netos) $($r.Json.datos.cantidad_ventas)"))
    $r = Llamar '/indicadores/mensual'; Guardar 'indicadores_mensual' $r
    $pruebas.Add((P 'GET /indicadores/mensual: meses con ventas' $meses @($r.Json.datos).Count))
    $pruebas.Add((P 'GET /indicadores/mensual: suma de meses = total (redondeo)' 'SI' $(if ([math]::Abs(($r.Json.datos | Measure-Object ingresos_netos -Sum).Sum - [double]$kpi.ingresos) -le 0.5) { 'SI' } else { 'NO' })))
    $r = Llamar '/productos/ranking?criterio=INGRESOS&top=5'; Guardar 'productos_ranking' $r
    $pruebas.Add((P 'GET /productos/ranking (INGRESOS): puesto 1 = DW' "$($top1.id) $(N2 $top1.ingresos)" "$($r.Json.datos[0].id_producto) $(N2 $r.Json.datos[0].ingresos_netos)"))
    $r = Llamar '/productos/ranking?criterio=unidades&top=3'
    $pruebas.Add((P 'GET /productos/ranking (unidades, sin distinguir mayúsculas): puesto 1 = DW' "200 $maxU" "$($r.Estado) $($r.Json.datos[0].unidades)"))
    $r = Llamar "/productos/$($top1.id)"; Guardar 'producto' $r
    $pruebas.Add((P "GET /productos/$($top1.id): ingresos = DW y stock en 4 sucursales" "$(N2 $top1.ingresos) 4" "$(N2 $r.Json.datos.indicadores.ingresos_netos) $(@($r.Json.datos.stock_por_sucursal).Count)"))
    $r = Llamar '/sucursales'; Guardar 'sucursales' $r
    $pruebas.Add((P 'GET /sucursales: 4 sucursales' 4 @($r.Json.datos).Count))
    $pruebas.Add((P 'GET /sucursales: suma de ingresos = total y participación 100 %' 'SI' $(if ([math]::Abs(($r.Json.datos | Measure-Object ingresos_netos -Sum).Sum - [double]$kpi.ingresos) -le 0.5 -and [math]::Abs(($r.Json.datos | Measure-Object participacion_pct -Sum).Sum - 100) -le 0.1) { 'SI' } else { 'NO' })))
    $r = Llamar '/clusters'; Guardar 'clusters' $r
    $pruebas.Add((P 'GET /clusters: modelo vigente, 3 clústeres y 500 clientes' "$modelo 3 $($kpi.clientes)" "$($r.Json.modelo.id_modelo) $(@($r.Json.datos).Count) $(($r.Json.datos | Measure-Object clientes -Sum).Sum)"))
    $r = Llamar '/clusters/3'; Guardar 'cluster' $r
    $pruebas.Add((P 'GET /clusters/3: detalle y 5 clientes representativos' '3 5' "$($r.Json.datos.cluster) $(@($r.Json.datos.clientes_representativos).Count)"))
    $r = Llamar '/segmentacion?pagina=1&tamano=5'; Guardar 'segmentacion' $r
    $pruebas.Add((P 'GET /segmentacion: total, página de 5 y páginas' "$($kpi.clientes) 5 $([math]::Ceiling($kpi.clientes / 5))" "$($r.Json.paginacion.total) $(@($r.Json.datos).Count) $($r.Json.paginacion.paginas)"))
    $r = Llamar '/segmentacion?cluster=3&tamano=200'
    $pruebas.Add((P 'GET /segmentacion?cluster=3: total = DW' $cl3 $r.Json.paginacion.total))
    $r = Llamar "/segmentacion/$($cli.id)"; Guardar 'segmentacion_cliente' $r
    $pruebas.Add((P "GET /segmentacion/$($cli.id): clúster = DW" $cli.cluster $r.Json.datos.cluster))

    $errores = @(
        ,@('Rango de fechas invertido', '/indicadores?fecha_inicio=2026-06-01&fecha_fin=2026-01-01', 400, 'RANGO_FECHAS_INVALIDO')
        ,@('Fecha con formato inválido', '/indicadores?fecha_inicio=2026-13-01', 400, 'PARAMETRO_INVALIDO')
        ,@('Criterio de ranking no válido', '/productos/ranking?criterio=MARGEN', 400, 'PARAMETRO_INVALIDO')
        ,@('top fuera de rango', '/productos/ranking?top=0', 400, 'PARAMETRO_INVALIDO')
        ,@('Tamaño de página fuera de rango', '/segmentacion?tamano=1000', 400, 'PARAMETRO_INVALIDO')
        ,@('Producto inexistente', '/productos/P999', 404, 'PRODUCTO_NO_ENCONTRADO')
        ,@('Cliente sin segmentar', '/segmentacion/C9999', 404, 'CLIENTE_NO_SEGMENTADO')
        ,@('Clúster inexistente', '/clusters/9', 404, 'CLUSTER_NO_ENCONTRADO')
        ,@('Ruta inexistente', '/ruta-inexistente', 404, 'RECURSO_NO_ENCONTRADO')
    )
    foreach ($e in $errores) {
        $r = Llamar $e[1]
        $pruebas.Add((P "Error: $($e[0]) ($($e[1]))" "$($e[2]) $($e[3])" "$($r.Estado) $($r.Json.error.codigo)"))
        if ($e[0] -eq 'Rango de fechas invertido') { Guardar 'error_400' $r }
        if ($e[0] -eq 'Producto inexistente') { Guardar 'error_404' $r }
    }
    $openapi = Invoke-WebRequest -Uri "http://127.0.0.1:$puerto/openapi.json" -TimeoutSec 30
    New-Item -ItemType Directory -Path (Join-Path $raiz 'docs\api') -Force | Out-Null
    ($openapi.Content | ConvertFrom-Json -Depth 50 | ConvertTo-Json -Depth 50) | Set-Content -LiteralPath (Join-Path $raiz 'docs\api\openapi.json') -Encoding utf8NoBOM
    $rutasDoc = @(($openapi.Content | ConvertFrom-Json -Depth 50).paths.PSObject.Properties.Name)
    $pruebas.Add((P 'OpenAPI: rutas documentadas' 11 $rutasDoc.Count))
} finally {
    Stop-Process -Id $proc.Id -Force -ErrorAction SilentlyContinue
}

# Seguridad
$s1 = SqlApi 'SELECT COUNT(*) FROM bi.Ventas'
$pruebas.Add((P 'Login de la API: lectura de vistas bi' 0 $s1.Codigo))
$s2 = SqlApi 'SELECT TOP (1) 1 FROM dw.Fact_Ventas'
$pruebas.Add((P 'Login de la API: sin acceso a las tablas dw' 'denegado' $(if ($s2.Codigo -ne 0 -and $s2.Salida -match 'denied|denegad') { 'denegado' } else { 'permitido' })))
$s3 = SqlApi "EXEC rpt.usp_ranking_productos '2026-01-01', '2026-01-31', 'INGRESOS', 1"
$pruebas.Add((P 'Login de la API: ejecución de procedimientos rpt' 0 $s3.Codigo))
$fuga = @(Get-ChildItem -LiteralPath $api -Recurse -File -Include '*.py', '*.txt', '*.json' | Where-Object { $_.FullName -notmatch '\\\.venv\\' } | Select-String -SimpleMatch $cfg['SQL_API_PASSWORD'] -ErrorAction SilentlyContinue)
$pruebas.Add((P 'Sin credenciales en el código fuente de la API' 0 $fuga.Count))

$ok = -not ($pruebas | Where-Object Estado -ne 'OK')
$w = 220
$txt = @(
    "=== API REST - $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') ===",
    "$versiones | base: $base | login: $usr (solo lectura)",
    '', '--- PRUEBAS ---', ($pruebas | Format-Table -AutoSize | Out-String -Width $w).Trim(),
    '', "RESULTADO: $(if ($ok) { 'TODO OK' } else { 'HAY FALLAS' })"
)
($txt -join "`n") | Set-Content -LiteralPath (Join-Path $evDir 'api.txt') -Encoding utf8NoBOM
Write-Host ($txt -join "`n")
[pscustomobject]@{ Ok = $ok; Pruebas = $pruebas; Versiones = $versiones; Puerto = $puerto }
if (-not $ok) { exit 1 }
