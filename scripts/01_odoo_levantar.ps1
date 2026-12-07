#requires -Version 7
<#
  Fase 1 - Odoo 16 en Docker (PostgreSQL solo como motor interno).
  1) Verifica Docker y puerto  2) Levanta PostgreSQL  3) Crea la base e instala smartcommerce360
  4) Sincroniza la contraseña del admin con .env  5) Levanta Odoo  6) Prueba login y API
  Idempotente. Uso: pwsh scripts/01_odoo_levantar.ps1
#>
$ErrorActionPreference = 'Stop'
$raiz    = Split-Path -Parent $PSScriptRoot
$compose = Join-Path $raiz 'odoo\docker-compose.yml'
$envFile = Join-Path $raiz '.env'
if (-not (Test-Path -LiteralPath $envFile)) { throw 'Falta .env: copiar .env.example como .env y completarlo.' }

$cfg = @{}
foreach ($l in Get-Content -LiteralPath $envFile) {
    if ($l -match '^\s*([A-Za-z0-9_]+)\s*=(.*)$') { $cfg[$Matches[1]] = $Matches[2].Trim() }
}
foreach ($k in 'ODOO_DB', 'ODOO_USER', 'ODOO_PASSWORD', 'ODOO_PORT', 'ODOO_PG_USER', 'ODOO_PG_PASSWORD') {
    if (-not $cfg[$k]) { throw "La variable $k está vacía en .env" }
}
$db   = $cfg['ODOO_DB']
$port = [int]$cfg['ODOO_PORT']
$base = "http://127.0.0.1:$port"

function DC {
    & docker compose -f $compose --env-file $envFile @args | Out-Host
    if ($LASTEXITCODE -ne 0) { throw "docker compose $($args -join ' ') falló (código $LASTEXITCODE)" }
}
function Psql([string]$baseDatos, [string]$sql) {
    "$(& docker compose -f $compose --env-file $envFile exec -T db psql -U $cfg['ODOO_PG_USER'] -d $baseDatos -tAc $sql 2>$null)".Trim()
}

Write-Host '[1/6] Verificando Docker y puerto...' -ForegroundColor Cyan
& docker info --format '{{.ServerVersion}}' *> $null
if ($LASTEXITCODE -ne 0) { throw 'Docker Desktop no está en ejecución.' }
if (-not (@(docker ps --format '{{.Names}}') -contains 'sc360-odoo')) {
    $tcp = [System.Net.Sockets.TcpClient]::new()
    try { $ocupado = $tcp.ConnectAsync('127.0.0.1', $port).Wait(700) -and $tcp.Connected } catch { $ocupado = $false } finally { $tcp.Dispose() }
    if ($ocupado) { throw "El puerto $port está ocupado por otro proceso o contenedor (p. ej. payveci-dev/odoo-1). Detenlo o cambia ODOO_PORT en .env." }
}

Write-Host '[2/6] Descargando imágenes y levantando PostgreSQL...' -ForegroundColor Cyan
DC pull --quiet
DC up -d --wait db

Write-Host '[3/6] Base de datos y módulo...' -ForegroundColor Cyan
$estado = ''
if ((Psql 'postgres' "SELECT 1 FROM pg_database WHERE datname='$db'") -eq '1') {
    $estado = Psql $db "SELECT state FROM ir_module_module WHERE name='smartcommerce360'"
}
if ($estado -ne 'installed') {
    Write-Host "      Creando '$db' e instalando smartcommerce360 (la primera vez tarda 1-3 min)..."
    DC run --rm -T odoo odoo -d $db -i smartcommerce360 --without-demo=all --stop-after-init
    $estado = Psql $db "SELECT state FROM ir_module_module WHERE name='smartcommerce360'"
    if ($estado -ne 'installed') { throw "El módulo no quedó instalado (estado: '$estado')" }
} else { Write-Host '      Base existente con smartcommerce360 instalado.' }

Write-Host '[4/6] Sincronizando contraseña del administrador con .env...' -ForegroundColor Cyan
$clave = $cfg['ODOO_PASSWORD'] -replace '\\', '\\' -replace "'", "\'"
$py = @"
u = env.ref('base.user_admin')
u.write({'password': '$clave'})
env.cr.commit()
print('ADMIN_OK', u.login)
"@
$res = $py | & docker compose -f $compose --env-file $envFile run --rm -T odoo odoo shell -d $db 2>&1
if (-not ($res -match 'ADMIN_OK')) { $res | Select-Object -Last 20 | Out-Host; throw 'No se pudo fijar la contraseña del administrador.' }

Write-Host '[5/6] Levantando Odoo...' -ForegroundColor Cyan
DC up -d odoo
$listo = $false
for ($i = 0; $i -lt 60 -and -not $listo; $i++) {
    try { $listo = (Invoke-WebRequest -Uri "$base/web/login" -TimeoutSec 30 -SkipHttpErrorCheck).StatusCode -eq 200 } catch { }
    if (-not $listo) { Start-Sleep -Seconds 2 }
}
if (-not $listo) { DC logs --tail 40 odoo; throw "Odoo no respondió en $base" }

Write-Host '[6/6] Probando autenticación y API del módulo...' -ForegroundColor Cyan
$body = @{ jsonrpc = '2.0'; method = 'call'; params = @{ db = $db; login = $cfg['ODOO_USER']; password = $cfg['ODOO_PASSWORD'] } } | ConvertTo-Json -Depth 5
$auth = Invoke-RestMethod -Uri "$base/web/session/authenticate" -Method Post -ContentType 'application/json' -Body $body -SessionVariable sesion
if (-not $auth.result.uid) { throw "Autenticación fallida: $($auth.error.data.message)" }
$totales = [ordered]@{}
foreach ($e in 'clientes', 'categorias', 'productos', 'sucursales', 'inventario', 'ventas', 'detalles') {
    $totales[$e] = (Invoke-RestMethod -Uri "$base/smartcommerce/api/${e}?offset=0&limit=1" -WebSession $sesion).total
}
Write-Host "Odoo listo en $base (base '$db')" -ForegroundColor Green

[pscustomobject]@{
    Url     = $base
    Base    = $db
    Usuario = $cfg['ODOO_USER']
    Uid     = $auth.result.uid
    Version = $auth.result.server_version
    Totales = ($totales.GetEnumerator() | ForEach-Object { "$($_.Key)=$($_.Value)" }) -join ', '
}
