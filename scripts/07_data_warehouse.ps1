#requires -Version 7
<#
  Fase 4 - Data Warehouse dimensional en SQL Server.
  1) Base y esquemas dw/ctl         (sql/dw/01_crear_dw.sql)
  2) Dimensiones                    (sql/dw/02_dimensiones.sql)
  3) Control del ETL                (sql/dw/03_control_etl.sql)
  4) Hechos                         (sql/dw/04_hechos.sql)
  5) Dim_Fecha y miembros -1        (sql/dw/05_dim_fecha.sql, 06_miembros_desconocidos.sql)
  6) Verificación de estructura, calendario e integridad (sql/dw/08_pruebas_integridad.sql)
  Idempotente. -Recrear elimina y vuelve a crear la base (se pierden los datos cargados).
  Uso: pwsh scripts/07_data_warehouse.ps1 [-Recrear] [-FechaInicio 2025-01-01] [-FechaFin 2027-12-31]
  Evidencia: evidencias/fase4/data_warehouse.txt
#>
param([switch]$Recrear, [string]$FechaInicio = '2025-01-01', [string]$FechaFin = '2027-12-31')
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '_comun.ps1')
$raiz   = Get-Sc360Raiz
$cfg    = Get-Sc360Config
$db     = $cfg['SQL_DB_DW']
$stg    = $cfg['SQL_DB_STAGING']
$op     = $cfg['SQL_DB_OPERACIONAL']
if (-not $db) { throw 'SQL_DB_DW está vacío en .env' }
$sqlDir = Join-Path $raiz 'sql\dw'
$evDir  = Join-Path $raiz 'evidencias\fase4'
New-Item -ItemType Directory -Path $evDir -Force | Out-Null

Write-Host "[1/4] Base $db..." -ForegroundColor Cyan
if ($Recrear -and (Get-Sc360SqlValor -Consulta "SELECT COUNT(*) FROM sys.databases WHERE name = N'$db'") -eq '1') {
    Invoke-Sc360Sql -Consulta "ALTER DATABASE [$db] SET SINGLE_USER WITH ROLLBACK IMMEDIATE; DROP DATABASE [$db];" | Out-Null
    Write-Host "      Base $db eliminada por -Recrear" -ForegroundColor Yellow
}
Write-Host '[2/4] Esquemas, dimensiones, control y hechos...' -ForegroundColor Cyan
foreach ($f in '01_crear_dw.sql', '02_dimensiones.sql', '03_control_etl.sql', '04_hechos.sql') {
    Invoke-Sc360Sql -Archivo (Join-Path $sqlDir $f) -Variables @{ DB = $db } | Out-Host
}
Write-Host "[3/4] Dim_Fecha ($FechaInicio a $FechaFin) y miembros desconocidos..." -ForegroundColor Cyan
Invoke-Sc360Sql -Archivo (Join-Path $sqlDir '05_dim_fecha.sql') -Variables @{ DB = $db; FECHA_INICIO = $FechaInicio; FECHA_FIN = $FechaFin } | Out-Host
Invoke-Sc360Sql -Archivo (Join-Path $sqlDir '06_miembros_desconocidos.sql') -Variables @{ DB = $db } | Out-Host

Write-Host '[4/4] Verificación...' -ForegroundColor Cyan
$tablas = @(Get-Sc360SqlTabla -Base $db -Consulta "SELECT CONCAT(s.name, '.', t.name) AS Tabla, SUM(p.rows) AS Registros FROM sys.tables t JOIN sys.schemas s ON s.schema_id = t.schema_id JOIN sys.partitions p ON p.object_id = t.object_id AND p.index_id IN (0, 1) WHERE s.name IN ('dw', 'ctl') GROUP BY s.name, t.name ORDER BY s.name DESC, t.name")
$claves = @(Get-Sc360SqlTabla -Base $db -Consulta "SELECT CONCAT(OBJECT_SCHEMA_NAME(parent_object_id), '.', OBJECT_NAME(parent_object_id)) AS Tabla, RTRIM(type) AS Tipo, name AS Nombre FROM sys.objects WHERE type IN ('PK', 'F', 'UQ', 'C') AND OBJECT_SCHEMA_NAME(parent_object_id) IN ('dw', 'ctl')")
$estructura = foreach ($t in $tablas) {
    $k = @($claves | Where-Object { $_.Tabla -eq $t.Tabla })
    [pscustomobject]@{
        Tabla = $t.Tabla; Registros = $t.Registros
        PK = @($k | Where-Object Tipo -eq 'PK').Count; FK = @($k | Where-Object Tipo -eq 'F').Count
        UQ = @($k | Where-Object Tipo -eq 'UQ').Count; CHECK = @($k | Where-Object Tipo -eq 'C').Count
    }
}
$diccionario = @(Get-Sc360SqlTabla -Base $db -Consulta @"
SELECT CONCAT(s.name, '.', t.name) AS Tabla, c.name AS Columna,
       CASE WHEN ty.name IN ('decimal', 'numeric') THEN CONCAT(ty.name, '(', c.precision, ',', c.scale, ')')
            WHEN ty.name IN ('varchar', 'char', 'varbinary', 'binary') THEN CONCAT(ty.name, '(', IIF(c.max_length = -1, 'max', CAST(c.max_length AS varchar(10))), ')')
            WHEN ty.name IN ('nvarchar', 'nchar') THEN CONCAT(ty.name, '(', IIF(c.max_length = -1, 'max', CAST(c.max_length / 2 AS varchar(10))), ')')
            ELSE ty.name END AS Tipo,
       IIF(c.is_nullable = 1, 'SI', 'NO') AS Nulos,
       CASE WHEN c.is_identity = 1 THEN 'IDENTITY' WHEN cc.definition IS NOT NULL THEN 'CALCULADA' ELSE '' END AS Origen,
       ISNULL(cc.definition, '') AS Definicion
FROM sys.columns c
JOIN sys.tables t ON t.object_id = c.object_id
JOIN sys.schemas s ON s.schema_id = t.schema_id
JOIN sys.types ty ON ty.user_type_id = c.user_type_id
LEFT JOIN sys.computed_columns cc ON cc.object_id = c.object_id AND cc.column_id = c.column_id
WHERE s.name = 'dw'
ORDER BY t.name, c.column_id
"@)
$cal = @(Get-Sc360SqlTabla -Base $db -Consulta "SELECT COUNT(*) AS Filas, CONVERT(char(10), MIN(fecha), 23) AS Desde, CONVERT(char(10), MAX(fecha), 23) AS Hasta, DATEDIFF(DAY, MIN(fecha), MAX(fecha)) + 1 AS DiasRango FROM dw.Dim_Fecha")[0]
$src = @(Get-Sc360SqlTabla -Base $db -Consulta "SELECT CONVERT(char(10), MIN(f), 23) AS Minima, CONVERT(char(10), MAX(f), 23) AS Maxima FROM (SELECT fecha AS f FROM [$stg].stg.odoo_ventas UNION ALL SELECT fecha FROM [$stg].stg.csv_ventas_historicas UNION ALL SELECT fecha FROM [$stg].stg.csv_tendencias UNION ALL SELECT fecha FROM [$op].dbo.ventas) x")[0]
$desconocidos = [int](Get-Sc360SqlValor -Base $db -Consulta 'SELECT (SELECT COUNT(*) FROM dw.Dim_Cliente WHERE sk_cliente = -1) + (SELECT COUNT(*) FROM dw.Dim_Producto WHERE sk_producto = -1) + (SELECT COUNT(*) FROM dw.Dim_Sucursal WHERE sk_sucursal = -1)')
$integridad = @(Invoke-Sc360Sql -Base $db -Archivo (Join-Path $sqlDir '08_pruebas_integridad.sql') | Where-Object { $_ -match '\|' } | ForEach-Object {
    $c = $_.Split('|')
    [pscustomobject]@{ Prueba = $c[0]; Esperado = $c[1]; Obtenido = $c[2]; Detalle = $c[3]; Estado = $(if ($c[1] -eq $c[2]) { 'OK' } else { 'FALLA' }) }
})

function P([string]$prueba, $esperado, $obtenido) { [pscustomobject]@{ Prueba = $prueba; Esperado = "$esperado"; Obtenido = "$obtenido"; Estado = $(if ("$esperado" -eq "$obtenido") { 'OK' } else { 'FALLA' }) } }
$esperadas = 'dw.Dim_Cliente', 'dw.Dim_Fecha', 'dw.Dim_Producto', 'dw.Dim_Sucursal', 'dw.Fact_Inventario', 'dw.Fact_Tendencias', 'dw.Fact_Ventas', 'ctl.Control_Carga', 'ctl.Ejecucion_ETL', 'ctl.Marca_Agua', 'ctl.Rechazos_DW'
$pruebas = [System.Collections.Generic.List[object]]::new()
$pruebas.Add((P 'Tablas del modelo y de control presentes' $esperadas.Count @($esperadas | Where-Object { $tablas.Tabla -contains $_ }).Count))
foreach ($par in @(@('dw.Fact_Ventas', 5), @('dw.Fact_Tendencias', 3), @('dw.Fact_Inventario', 3))) {
    $pruebas.Add((P "$($par[0]): claves foráneas (dimensiones + ejecución)" $par[1] (($estructura | Where-Object Tabla -eq $par[0]).FK)))
}
$pruebas.Add((P 'Fact_Ventas: clave de negocio única sistema_origen + id_detalle_origen' 'UQ_Fact_Ventas_origen' (@($claves | Where-Object Nombre -eq 'UQ_Fact_Ventas_origen').Nombre)))
$pruebas.Add((P 'Fact_Ventas: medidas calculadas (bruto, neto, costo, margen)' 4 @($diccionario | Where-Object { $_.Tabla -eq 'dw.Fact_Ventas' -and $_.Origen -eq 'CALCULADA' }).Count))
$pruebas.Add((P 'Dimensiones con clave sustituta IDENTITY' 3 @($diccionario | Where-Object { $_.Tabla -match 'Dim_(Cliente|Producto|Sucursal)$' -and $_.Origen -eq 'IDENTITY' }).Count))
$pruebas.Add((P 'Dim_Fecha continua (filas = días del rango)' $cal.DiasRango $cal.Filas))
$pruebas.Add((P "Dim_Fecha cubre la fecha mínima de las fuentes ($($src.Minima))" 'SI' $(if ($cal.Desde -le $src.Minima) { 'SI' } else { 'NO' })))
$pruebas.Add((P "Dim_Fecha cubre la fecha máxima de las fuentes ($($src.Maxima))" 'SI' $(if ($cal.Hasta -ge $src.Maxima) { 'SI' } else { 'NO' })))
$pruebas.Add((P 'Miembros desconocidos (cliente, producto, sucursal)' 3 $desconocidos))
foreach ($i in $integridad) { $pruebas.Add((P $i.Prueba $i.Esperado $i.Obtenido)) }
$ok = -not ($pruebas | Where-Object Estado -ne 'OK')

$w = 220
$txt = @(
    "=== DATA WAREHOUSE - $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') ===",
    "Servidor: $($cfg['SQL_SERVER']) | Base: $db | Dim_Fecha: $($cal.Desde) a $($cal.Hasta) ($($cal.Filas) fechas) | Fuentes: $($src.Minima) a $($src.Maxima)",
    '', '--- ESTRUCTURA ---', ($estructura | Format-Table -AutoSize | Out-String -Width $w).Trim(),
    '', '--- PRUEBAS ---', ($pruebas | Format-Table -AutoSize | Out-String -Width $w).Trim(),
    '', '--- DETALLE DE LAS PRUEBAS DE INTEGRIDAD ---', ($integridad | Format-Table Prueba, Obtenido, Detalle -AutoSize | Out-String -Width $w).Trim(),
    '', "RESULTADO: $(if ($ok) { 'TODO OK' } else { 'HAY FALLAS' })"
)
($txt -join "`n") | Set-Content -LiteralPath (Join-Path $evDir 'data_warehouse.txt') -Encoding utf8NoBOM
Write-Host ($txt -join "`n")

[pscustomobject]@{ Ok = $ok; Base = $db; Estructura = $estructura; Diccionario = $diccionario; Calendario = $cal; Fuentes = $src; Pruebas = $pruebas; Integridad = $integridad }
if (-not $ok) { exit 1 }
