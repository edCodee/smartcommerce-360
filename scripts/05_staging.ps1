#requires -Version 7
<#
  Fase 3 - Staging Area en SQL Server (salida de KNIME, entrada de SSIS).
  1) Habilita la autenticación mixta si hace falta (una sola vez, PowerShell como administrador)
  2) Crea SC360_Staging, el esquema stg y sus tablas (sql/staging/01_crear_staging.sql)
  3) Crea o sincroniza el login de ETL con mínimo privilegio (sql/staging/02_seguridad_etl.sql)
  4) Prueba el login de ETL por TCP: lectura, escritura y aislamiento de las demás bases
  Idempotente. Uso: pwsh scripts/05_staging.ps1
  Evidencia: evidencias/fase3/staging.txt
#>
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '_comun.ps1')
$raiz   = Get-Sc360Raiz
$cfg    = Get-Sc360Config
foreach ($k in 'SQL_SERVER', 'SQL_DB_STAGING', 'SQL_ETL_USER', 'SQL_ETL_PASSWORD') {
    if (-not $cfg[$k]) { throw "$k está vacío en .env (ejecutar pwsh scripts/00_preparar_entorno.ps1)" }
}
$db     = $cfg['SQL_DB_STAGING']
$usr    = $cfg['SQL_ETL_USER']
$sqlDir = Join-Path $raiz 'sql\staging'
$evDir  = Join-Path $raiz 'evidencias\fase3'
New-Item -ItemType Directory -Path $evDir -Force | Out-Null

Write-Host '[1/4] Modo de autenticación de SQL Server...' -ForegroundColor Cyan
$soloWindows = Get-Sc360SqlValor -Consulta "SELECT CAST(SERVERPROPERTY('IsIntegratedSecurityOnly') AS int)"
if ($soloWindows -eq '1') {
    $esAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
    if (-not $esAdmin) { throw 'SQL Server solo admite autenticación de Windows. Ejecuta este script una vez en PowerShell 7 como administrador para habilitar el modo mixto.' }
    Invoke-Sc360Sql -Consulta "EXEC xp_instance_regwrite N'HKEY_LOCAL_MACHINE', N'Software\Microsoft\MSSQLServer\MSSQLServer', N'LoginMode', REG_DWORD, 2;" | Out-Null
    $servicio = if ($cfg['SQL_SERVER'] -match '\\(.+)$') { "MSSQL`$$($Matches[1])" } else { 'MSSQLSERVER' }
    Write-Host "      Modo mixto habilitado; reiniciando el servicio $servicio..." -ForegroundColor Yellow
    Restart-Service -Name $servicio -Force
    $listo = $false
    for ($i = 0; $i -lt 30 -and -not $listo; $i++) { Start-Sleep -Seconds 2; try { $listo = (Get-Sc360SqlValor -Consulta 'SELECT 1') -eq '1' } catch { } }
    if (-not $listo) { throw 'SQL Server no respondió después del reinicio.' }
    $modoAuth = 'Mixto (habilitado por este script)'
} else { $modoAuth = 'Mixto (ya estaba habilitado)' }
Write-Host "      $modoAuth"

Write-Host "[2/4] Base $db, esquema stg y tablas..." -ForegroundColor Cyan
Invoke-Sc360Sql -Archivo (Join-Path $sqlDir '01_crear_staging.sql') -Variables @{ DB = $db } | Out-Host

Write-Host "[3/4] Login de ETL $usr..." -ForegroundColor Cyan
$env:SC360_ETL_PASSWORD = $cfg['SQL_ETL_PASSWORD']
try { Invoke-Sc360Sql -Archivo (Join-Path $sqlDir '02_seguridad_etl.sql') -Variables @{ DB = $db; ETL_USER = $usr } | Out-Host }
finally { Remove-Item Env:SC360_ETL_PASSWORD -ErrorAction SilentlyContinue }

Write-Host '      Duplicados, procedimientos de control y permisos de ejecución...'
Invoke-Sc360Sql -Archivo (Join-Path $sqlDir '04_procedimientos_staging.sql') -Variables @{ DB = $db; ETL_USER = $usr } | Out-Host

Write-Host '[4/4] Prueba del login de ETL por TCP...' -ForegroundColor Cyan
$destino = if ($cfg['SQL_SERVER'] -match '\\') { "tcp:$($cfg['SQL_SERVER'])" } else { "tcp:$($cfg['SQL_SERVER']),1433" }
function SqlEtl([string]$consulta) {
    $a = @('-S', $destino, '-U', $usr, '-d', $db, '-b', '-W', '-h', '-1', '-s', '|', '-Q', "SET NOCOUNT ON; $consulta")
    if ($script:Sc360UsaC) { $a = @('-C') + $a }
    $env:SQLCMDPASSWORD = $cfg['SQL_ETL_PASSWORD']
    try { $o = & sqlcmd @a 2>&1 } finally { Remove-Item Env:SQLCMDPASSWORD -ErrorAction SilentlyContinue }
    if ($LASTEXITCODE -ne 0) { throw "Conexión del login de ETL fallida: $(@($o) -join ' ')" }
    @($o | ForEach-Object { "$_".Trim() } | Where-Object { $_ })
}
$id = @(SqlEtl "SELECT CONCAT(SUSER_SNAME(), '|', DB_NAME(), '|', IS_ROLEMEMBER('db_datareader'), '|', IS_ROLEMEMBER('db_datawriter'), '|', HAS_DBACCESS('$($cfg['SQL_DB_OPERACIONAL'])'), '|', IS_SRVROLEMEMBER('sysadmin'))")[0].Split('|')
$escritura = @(SqlEtl "BEGIN TRAN; INSERT INTO stg.rechazos (fuente, clave_negocio, motivo) VALUES ('prueba_conexion', 'x', 'prueba'); DELETE FROM stg.rechazos WHERE fuente = 'prueba_conexion'; ROLLBACK; SELECT 'ESCRITURA_OK';")[-1]
$tablas = @(SqlEtl "SELECT CONCAT(tabla, '|', registros) FROM stg.v_conteos ORDER BY tabla" | ForEach-Object { $c = $_.Split('|'); [pscustomobject]@{ Tabla = "stg.$($c[0])"; Registros = [int]$c[1] } })

$pruebas = @(
    [pscustomobject]@{ Prueba = 'Conexión TCP con autenticación SQL'; Resultado = "$($id[0]) en $($id[1])"; Estado = $(if ($id[0] -eq $usr) { 'OK' } else { 'FALLA' }) }
    [pscustomobject]@{ Prueba = 'Lectura (db_datareader)'; Resultado = $id[2]; Estado = $(if ($id[2] -eq '1') { 'OK' } else { 'FALLA' }) }
    [pscustomobject]@{ Prueba = 'Escritura (db_datawriter, en transacción revertida)'; Resultado = $escritura; Estado = $(if ($escritura -eq 'ESCRITURA_OK') { 'OK' } else { 'FALLA' }) }
    [pscustomobject]@{ Prueba = "Sin acceso a $($cfg['SQL_DB_OPERACIONAL'])"; Resultado = "HAS_DBACCESS = $($id[4])"; Estado = $(if ($id[4] -eq '0') { 'OK' } else { 'FALLA' }) }
    [pscustomobject]@{ Prueba = 'No es sysadmin'; Resultado = "IS_SRVROLEMEMBER = $($id[5])"; Estado = $(if ($id[5] -eq '0') { 'OK' } else { 'FALLA' }) }
)
$ok = -not ($pruebas | Where-Object { $_.Estado -ne 'OK' }) -and $tablas.Count -eq 11

$txt = @(
    "=== STAGING AREA - $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') ===",
    "Servidor: $($cfg['SQL_SERVER']) | Base: $db | Autenticación: $modoAuth | Conexión ETL: $destino",
    '', '--- PRUEBAS DEL LOGIN DE ETL ---', ($pruebas | Format-Table -AutoSize | Out-String -Width 200).Trim(),
    '', '--- TABLAS stg ---', ($tablas | Format-Table -AutoSize | Out-String -Width 200).Trim(),
    '', "RESULTADO: $(if ($ok) { 'TODO OK' } else { 'HAY FALLAS' })"
)
($txt -join "`n") | Set-Content -LiteralPath (Join-Path $evDir 'staging.txt') -Encoding utf8NoBOM
Write-Host ($txt -join "`n")

[pscustomobject]@{ Ok = $ok; Base = $db; ModoAuth = $modoAuth; Destino = $destino; Usuario = $usr; Pruebas = $pruebas; Tablas = $tablas }
if (-not $ok) { exit 1 }
