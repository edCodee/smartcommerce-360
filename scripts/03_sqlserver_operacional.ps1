#requires -Version 7
<#
  Fase 2 - Fuente operacional independiente en SQL Server.
  1) Verifica que el script generado por Odoo esté intacto (SHA256)
  2) Crea la base (sql/operacional/01_crear_base.sql)
  3) Ejecuta SIN MODIFICAR fuentes/generados/ventas_sqlserver.sql
  4) Verifica tablas, claves, restricciones, integridad local y rangos (sql/operacional/02_verificar_operacional.sql)
  5) Comprueba la disponibilidad para SSIS (autenticación Windows, permisos y proveedores OLE DB/ODBC)
  Idempotente: si las tablas ya están cargadas no se recarga. -Recrear elimina y vuelve a crear la base.
  Uso: pwsh scripts/03_sqlserver_operacional.ps1 [-Recrear]
  Evidencia: evidencias/fase2/sqlserver_operacional.txt
#>
param([switch]$Recrear)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '_comun.ps1')
$raiz   = Get-Sc360Raiz
$cfg    = Get-Sc360Config
$db     = $cfg['SQL_DB_OPERACIONAL']
$fuente = Join-Path $raiz 'fuentes\generados\ventas_sqlserver.sql'
$sqlDir = Join-Path $raiz 'sql\operacional'
$evDir  = Join-Path $raiz 'evidencias\fase2'
New-Item -ItemType Directory -Path $evDir -Force | Out-Null
if (-not (Get-Command sqlcmd -ErrorAction SilentlyContinue)) { throw 'sqlcmd no está en el PATH.' }
if (-not $db) { throw 'SQL_DB_OPERACIONAL está vacío en .env' }

Write-Host '[1/5] Integridad de las fuentes...' -ForegroundColor Cyan
& (Join-Path $PSScriptRoot 'hash_fuentes.ps1') -Verificar

Write-Host "[2/5] Base $db en $($cfg['SQL_SERVER'])..." -ForegroundColor Cyan
if ($Recrear -and (Get-Sc360SqlValor -Consulta "SELECT COUNT(*) FROM sys.databases WHERE name = N'$db'") -eq '1') {
    Invoke-Sc360Sql -Consulta "ALTER DATABASE [$db] SET SINGLE_USER WITH ROLLBACK IMMEDIATE; DROP DATABASE [$db];" | Out-Null
    Write-Host "      Base $db eliminada por -Recrear" -ForegroundColor Yellow
}
Invoke-Sc360Sql -Archivo (Join-Path $sqlDir '01_crear_base.sql') -Variables @{ DB = $db } | Out-Host

Write-Host '[3/5] Script generado por Odoo...' -ForegroundColor Cyan
$tablas = Get-Sc360SqlValor -Base $db -Consulta "SELECT COUNT(*) FROM sys.tables WHERE schema_id = SCHEMA_ID('dbo') AND name IN ('ventas', 'detalle_ventas')"
if ($tablas -eq '0') {
    try {
        Invoke-Sc360Sql -Base $db -Archivo $fuente | Out-Host
        $modo = 'Archivo original ejecutado directamente con sqlcmd'
    } catch {
        Write-Host "      Primer intento fallido: $($_.Exception.Message)" -ForegroundColor Yellow
        $tmp = Join-Path $env:TEMP 'sc360_ventas_sqlserver_sin_bom.sql'
        [System.IO.File]::WriteAllText($tmp, [System.IO.File]::ReadAllText($fuente, [System.Text.Encoding]::UTF8), [System.Text.UTF8Encoding]::new($false))
        try { Invoke-Sc360Sql -Base $db -Archivo $tmp | Out-Host } finally { Remove-Item -LiteralPath $tmp -ErrorAction SilentlyContinue }
        $modo = 'Copia temporal sin BOM (contenido idéntico al original)'
    }
    Write-Host "      Cargado: $modo" -ForegroundColor Green
} elseif ($tablas -eq '2') {
    $modo = 'Tablas ya cargadas previamente (no se recarga)'
    Write-Host "      $modo"
} else { throw "La base $db tiene un estado parcial; ejecutar con -Recrear." }

Write-Host '[4/5] Verificación de estructura y registros...' -ForegroundColor Cyan
$consulta = @"
SELECT CONCAT(
 (SELECT COUNT(*) FROM dbo.ventas), '|',
 (SELECT COUNT(*) FROM dbo.detalle_ventas), '|',
 (SELECT COUNT(*) FROM sys.key_constraints WHERE type = 'PK' AND parent_object_id IN (OBJECT_ID('dbo.ventas'), OBJECT_ID('dbo.detalle_ventas'))), '|',
 (SELECT COUNT(*) FROM sys.foreign_keys WHERE parent_object_id = OBJECT_ID('dbo.detalle_ventas') AND referenced_object_id = OBJECT_ID('dbo.ventas')), '|',
 (SELECT COUNT(*) FROM sys.check_constraints WHERE parent_object_id = OBJECT_ID('dbo.detalle_ventas')), '|',
 (SELECT COUNT(*) FROM dbo.detalle_ventas d WHERE NOT EXISTS (SELECT 1 FROM dbo.ventas v WHERE v.id_venta = d.id_venta)), '|',
 (SELECT COUNT(*) FROM dbo.ventas v WHERE NOT EXISTS (SELECT 1 FROM dbo.detalle_ventas d WHERE d.id_venta = v.id_venta)), '|',
 (SELECT CONVERT(char(10), MIN(fecha), 23) FROM dbo.ventas), '|',
 (SELECT CONVERT(char(10), MAX(fecha), 23) FROM dbo.ventas))
"@
$p = (Get-Sc360SqlValor -Base $db -Consulta $consulta).Split('|')
$res = [ordered]@{
    Ventas = [int]$p[0]; Detalles = [int]$p[1]; PK = [int]$p[2]; FK = [int]$p[3]; Check = [int]$p[4]
    DetallesSinVenta = [int]$p[5]; VentasSinDetalle = [int]$p[6]; FechaMin = $p[7]; FechaMax = $p[8]
}
$ok = $res.Ventas -eq 2000 -and $res.Detalles -eq 6000 -and $res.PK -eq 2 -and $res.FK -eq 1 -and $res.Check -ge 2 -and $res.DetallesSinVenta -eq 0 -and $res.VentasSinDetalle -eq 0

$colQ = @"
SELECT c.TABLE_NAME, c.COLUMN_NAME,
 CASE WHEN c.DATA_TYPE IN ('decimal', 'numeric') THEN CONCAT(c.DATA_TYPE, '(', c.NUMERIC_PRECISION, ',', c.NUMERIC_SCALE, ')')
      WHEN c.CHARACTER_MAXIMUM_LENGTH IS NOT NULL THEN CONCAT(c.DATA_TYPE, '(', c.CHARACTER_MAXIMUM_LENGTH, ')')
      ELSE c.DATA_TYPE END,
 c.IS_NULLABLE,
 ISNULL((SELECT STRING_AGG(CASE tc.CONSTRAINT_TYPE WHEN 'PRIMARY KEY' THEN 'PK' WHEN 'FOREIGN KEY' THEN 'FK' ELSE tc.CONSTRAINT_TYPE END, ',')
         FROM INFORMATION_SCHEMA.KEY_COLUMN_USAGE k
         JOIN INFORMATION_SCHEMA.TABLE_CONSTRAINTS tc ON tc.CONSTRAINT_NAME = k.CONSTRAINT_NAME
         WHERE k.TABLE_NAME = c.TABLE_NAME AND k.COLUMN_NAME = c.COLUMN_NAME), '')
FROM INFORMATION_SCHEMA.COLUMNS c
ORDER BY CASE c.TABLE_NAME WHEN 'ventas' THEN 0 ELSE 1 END, c.ORDINAL_POSITION
"@
$columnas = @(Invoke-Sc360Sql -Base $db -Consulta $colQ | Where-Object { $_.Trim() } | ForEach-Object {
    $c = $_.Split('|')
    [pscustomobject]@{ Tabla = $c[0]; Columna = $c[1]; Tipo = $c[2]; AdmiteNulos = $c[3]; Clave = $(if ($c.Count -gt 4) { $c[4] } else { '' }) }
})

Write-Host '[5/5] Disponibilidad para SSIS...' -ForegroundColor Cyan
$oledb = @()
try { $oledb = @([System.Data.OleDb.OleDbEnumerator]::new().GetElements() | ForEach-Object { "$($_.SOURCES_NAME)" } | Where-Object { $_ -match 'MSOLEDBSQL|SQLOLEDB|SQLNCLI' } | Sort-Object -Unique) } catch { }
if (-not $oledb) { $oledb = @('MSOLEDBSQL19', 'MSOLEDBSQL', 'SQLNCLI11', 'SQLOLEDB' | Where-Object { Test-Path -LiteralPath "Registry::HKEY_CLASSES_ROOT\$_" }) }
$odbc = @(Get-OdbcDriver -Platform '64-bit' -ErrorAction SilentlyContinue | Where-Object { $_.Name -match 'ODBC Driver \d+ for SQL Server' } | ForEach-Object { $_.Name })
$acc = (Get-Sc360SqlValor -Base $db -Consulta "SELECT CONCAT(SUSER_SNAME(), '|', HAS_PERMS_BY_NAME('dbo.ventas', 'OBJECT', 'SELECT'), '|', HAS_PERMS_BY_NAME('dbo.detalle_ventas', 'OBJECT', 'SELECT'))").Split('|')
$lectura = $acc[1] -eq '1' -and $acc[2] -eq '1'
$ok = $ok -and $lectura -and ($oledb.Count -gt 0)

$verif = Invoke-Sc360Sql -Base $db -Archivo (Join-Path $sqlDir '02_verificar_operacional.sql') -ConEncabezados
$txt = @(
    "=== SQL SERVER OPERACIONAL - $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') ===",
    "Servidor: $($cfg['SQL_SERVER']) | Base: $db | Carga: $modo",
    "Acceso SSIS: login $($acc[0]) | SELECT ventas=$($acc[1]) detalle_ventas=$($acc[2]) | OLE DB: $($oledb -join ', ') | ODBC: $($odbc -join ', ')",
    ''
) + $verif + @('', "RESULTADO: $(if ($ok) { 'TODO OK' } else { 'HAY FALLAS' })")
($txt -join "`n") | Set-Content -LiteralPath (Join-Path $evDir 'sqlserver_operacional.txt') -Encoding utf8NoBOM
Write-Host ($txt -join "`n")

[pscustomobject]@{
    Ok = $ok; Base = $db; Servidor = $cfg['SQL_SERVER']; Modo = $modo; Resumen = [pscustomobject]$res; Columnas = $columnas
    Login = $acc[0]; Lectura = $lectura; OleDb = ($oledb -join ', '); Odbc = ($odbc -join ', ')
}
if (-not $ok) { exit 1 }
