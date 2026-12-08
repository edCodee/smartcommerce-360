#requires -Version 7
<#
  Fase 8 - Segmentación de clientes con K-Means.
  1) Crea el entorno virtual ml/.venv (Python 3.13) e instala ml/requirements.txt; congela versiones en requirements-lock.txt
  2) Crea el esquema ml del DW (sql/ml/01_esquema_ml.sql)
  3) Entrena dos veces (ml/segmentacion_kmeans.py) y verifica reproducibilidad y coherencia con el DW
  Uso: pwsh scripts/12_kmeans.ps1 [-Reinstalar]
  Evidencia: evidencias/fase8/kmeans.txt y gráficos
#>
param([switch]$Reinstalar)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '_comun.ps1')
$raiz  = Get-Sc360Raiz
$cfg   = Get-Sc360Config
$db    = $cfg['SQL_DB_DW']
$ml    = Join-Path $raiz 'ml'
$venv  = Join-Path $ml '.venv'
$py    = Join-Path $venv 'Scripts\python.exe'
$evDir = Join-Path $raiz 'evidencias\fase8'
New-Item -ItemType Directory -Path $evDir -Force | Out-Null

Write-Host '[1/4] Entorno de Python...' -ForegroundColor Cyan
if ($Reinstalar -and (Test-Path $venv)) { Remove-Item -LiteralPath $venv -Recurse -Force }
if (-not (Test-Path $py)) {
    & py -3.13 -m venv $venv
    if ($LASTEXITCODE -ne 0) { throw 'No se pudo crear el entorno virtual con Python 3.13 (py -3.13)' }
}
& $py -m pip install --upgrade pip --quiet --disable-pip-version-check
& $py -m pip install -r (Join-Path $ml 'requirements.txt') --quiet --disable-pip-version-check
if ($LASTEXITCODE -ne 0) { throw 'pip install falló' }
& $py -m pip freeze --disable-pip-version-check | Set-Content -LiteralPath (Join-Path $ml 'requirements-lock.txt') -Encoding utf8NoBOM
$versionPy = (& $py --version 2>&1 | Out-String).Trim()
$paquetes = (& $py -c "import pandas, sklearn, matplotlib, pyodbc, numpy; print(f'pandas {pandas.__version__} | scikit-learn {sklearn.__version__} | numpy {numpy.__version__} | matplotlib {matplotlib.__version__} | pyodbc {pyodbc.version}')" | Out-String).Trim()
Write-Host "      $versionPy | $paquetes"

Write-Host '[2/4] Esquema ml en el DW...' -ForegroundColor Cyan
Invoke-Sc360Sql -Archivo (Join-Path $raiz 'sql\ml\01_esquema_ml.sql') -Variables @{ DB = $db } | Out-Null

$env:PYTHONIOENCODING = 'utf-8'
$corridas = for ($i = 1; $i -le 2; $i++) {
    Write-Host "[3/4] Entrenamiento $i de 2..." -ForegroundColor Cyan
    $o = & $py (Join-Path $ml 'segmentacion_kmeans.py') 2>&1
    if ($LASTEXITCODE -ne 0) { throw "El entrenamiento falló:`n$(($o | Out-String).Trim())" }
    $linea = @($o | ForEach-Object { "$_" } | Where-Object { $_ -like 'RESULTADO_JSON|*' })[-1]
    if (-not $linea) { throw "El script de Python no devolvió resultados:`n$(($o | Out-String).Trim())" }
    $linea.Substring('RESULTADO_JSON|'.Length) | ConvertFrom-Json
}
$r = $corridas[-1]

Write-Host '[4/4] Verificación...' -ForegroundColor Cyan
function P([string]$prueba, $esperado, $obtenido) { [pscustomobject]@{ Prueba = $prueba; Esperado = "$esperado"; Obtenido = "$obtenido"; Estado = $(if ("$esperado" -eq "$obtenido") { 'OK' } else { 'FALLA' }) } }
$v = @(Get-Sc360SqlTabla -Base $db -Consulta @"
SELECT (SELECT COUNT(DISTINCT sk_cliente) FROM dw.Fact_Ventas) AS clientes_dw,
       (SELECT COUNT(*) FROM ml.vw_segmentacion_vigente) AS clientes_seg,
       (SELECT COUNT(DISTINCT cluster) FROM ml.vw_segmentacion_vigente) AS clusters,
       (SELECT SUM(clientes) FROM ml.vw_clusters_vigentes) AS suma_resumen,
       (SELECT COUNT(DISTINCT CONCAT(sistema_origen, '|', id_venta_origen)) FROM dw.Fact_Ventas) AS ventas_dw,
       (SELECT SUM(frecuencia) FROM ml.vw_segmentacion_vigente) AS suma_frecuencia,
       (SELECT IIF(ABS((SELECT SUM(gasto_total) FROM ml.vw_segmentacion_vigente) - (SELECT SUM(total_neto) FROM dw.Fact_Ventas)) <= 5, 'SI', 'NO')) AS gasto_cuadra,
       (SELECT COUNT(*) FROM ml.Modelo_Ejecucion WHERE vigente = 1) AS vigentes,
       (SELECT CONVERT(varchar(20), silhouette) FROM ml.vw_modelo_vigente) AS silhouette_dw,
       (SELECT MIN(clientes) FROM ml.vw_clusters_vigentes) AS min_cluster
"@)[0]
$m1 = $corridas[0].id_modelo; $m2 = $corridas[1].id_modelo
$cambios = Get-Sc360SqlValor -Base $db -Consulta "SELECT COUNT(*) FROM ml.Segmentacion_Cliente a JOIN ml.Segmentacion_Cliente b ON b.sk_cliente = a.sk_cliente AND b.id_modelo = $m2 WHERE a.id_modelo = $m1 AND a.cluster <> b.cluster"
$pruebas = @(
    (P 'Un registro por cliente con compras válidas' $v.clientes_dw $v.clientes_seg)
    (P 'Clústeres del modelo (k = 3)' 3 $v.clusters)
    (P 'Suma de clientes por clúster = clientes segmentados' $v.clientes_seg $v.suma_resumen)
    (P 'Frecuencia = ventas distintas (sistema + id venta) del DW' $v.ventas_dw $v.suma_frecuencia)
    (P 'Gasto total = ingresos netos del DW (redondeo)' 'SI' $v.gasto_cuadra)
    (P 'Un único modelo vigente' 1 $v.vigentes)
    (P 'Silhouette guardado = calculado' ('{0:N6}' -f [decimal]$r.silhouette) ('{0:N6}' -f [decimal]$v.silhouette_dw))
    (P 'Silhouette en el rango válido (-1 a 1)' 'SI' $(if ([double]$r.silhouette -gt -1 -and [double]$r.silhouette -lt 1) { 'SI' } else { 'NO' }))
    (P 'Todos los clústeres tienen clientes' 'SI' $(if ([int]$v.min_cluster -gt 0) { 'SI' } else { 'NO' }))
    (P "Reproducibilidad: clientes que cambian de clúster entre los modelos $m1 y $m2" 0 $cambios)
    (P 'Mismo Silhouette en ambos entrenamientos' $corridas[0].silhouette $corridas[1].silhouette)
)
$ok = -not ($pruebas | Where-Object Estado -ne 'OK')
foreach ($g in $r.graficos) { Copy-Item -LiteralPath (Join-Path $ml "resultados\$g") -Destination $evDir -Force }

$w = 220
$txt = @(
    "=== SEGMENTACION K-MEANS - $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') ===",
    "$versionPy | $paquetes",
    "Modelo vigente: $($r.id_modelo) | clientes: $($r.n_clientes) | k: $($r.k) | semilla: $($r.semilla) | variables: $($r.variables -join ', ') | Silhouette: $($r.silhouette) | inercia: $($r.inercia)",
    '', '--- EVALUACION DE k ---', ($r.evaluacion | Format-Table -AutoSize | Out-String -Width $w).Trim(),
    '', '--- PERFILES ---', ($r.clusters | Format-Table cluster, segmento, clientes, porcentaje_clientes, gasto_promedio, frecuencia_promedio, edad_promedio, ticket_promedio, porcentaje_ingresos, categoria_principal -AutoSize | Out-String -Width $w).Trim(),
    '', '--- CENTROS ---', ($r.clusters | Format-Table cluster, centro_edad, centro_gasto, centro_frecuencia, centro_z_edad, centro_z_gasto, centro_z_frecuencia -AutoSize | Out-String -Width $w).Trim(),
    '', '--- PRUEBAS ---', ($pruebas | Format-Table -AutoSize | Out-String -Width $w).Trim(),
    '', "RESULTADO: $(if ($ok) { 'TODO OK' } else { 'HAY FALLAS' })"
)
($txt -join "`n") | Set-Content -LiteralPath (Join-Path $evDir 'kmeans.txt') -Encoding utf8NoBOM
Write-Host ($txt -join "`n")

[pscustomobject]@{ Ok = $ok; Resultado = $r; Pruebas = $pruebas; Python = $versionPy; Paquetes = $paquetes }
if (-not $ok) { exit 1 }
