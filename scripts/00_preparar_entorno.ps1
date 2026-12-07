#requires -Version 7
<#
  Prepara el entorno local después de clonar o actualizar el repositorio.
  - Verifica herramientas mínimas (git, docker)
  - Crea .env desde .env.example si no existe y agrega variables nuevas
  - Genera contraseñas aleatorias para las variables *PASSWORD vacías
  - Verifica que fuentes/ esté intacta (SHA256)
  Idempotente. Uso: pwsh scripts/00_preparar_entorno.ps1
#>
$ErrorActionPreference = 'Stop'
$raiz    = Split-Path -Parent $PSScriptRoot
$ejemplo = Join-Path $raiz '.env.example'
$envFile = Join-Path $raiz '.env'

foreach ($h in 'git', 'docker') {
    if (-not (Get-Command $h -ErrorAction SilentlyContinue)) { throw "Falta '$h' en el PATH. Revisa los requisitos en README.md." }
}
function NuevaClave { -join ((48..57) + (65..90) + (97..122) | Get-Random -Count 24 | ForEach-Object { [char]$_ }) }

if (-not (Test-Path -LiteralPath $envFile)) {
    Copy-Item -LiteralPath $ejemplo -Destination $envFile
    Write-Host 'Creado .env a partir de .env.example' -ForegroundColor Green
}
$lineas = [System.Collections.Generic.List[string]]@(Get-Content -LiteralPath $envFile)
$existentes = @{}
foreach ($l in $lineas) { if ($l -match '^\s*([A-Za-z0-9_]+)\s*=') { $existentes[$Matches[1]] = $true } }
$agregadas = @()
foreach ($l in Get-Content -LiteralPath $ejemplo) {
    if ($l -match '^\s*([A-Za-z0-9_]+)\s*=' -and -not $existentes.ContainsKey($Matches[1])) { $lineas.Add($l); $agregadas += $Matches[1] }
}
$generadas = @()
for ($i = 0; $i -lt $lineas.Count; $i++) {
    if ($lineas[$i] -match '^\s*([A-Za-z0-9_]*PASSWORD)\s*=\s*$') { $lineas[$i] = "$($Matches[1])=$(NuevaClave)"; $generadas += $Matches[1] }
}
if ($agregadas -or $generadas) {
    Set-Content -LiteralPath $envFile -Value $lineas -Encoding utf8NoBOM
    if ($agregadas) { Write-Host "Variables nuevas en .env: $($agregadas -join ', ')" -ForegroundColor Green }
    if ($generadas) { Write-Host "Contraseñas generadas: $($generadas -join ', ')" -ForegroundColor Green }
} else { Write-Host '.env al día' -ForegroundColor Cyan }

& (Join-Path $PSScriptRoot 'hash_fuentes.ps1') -Verificar
if ([Environment]::GetEnvironmentVariable('SC360_RAIZ', 'User') -ne $raiz) {
    [Environment]::SetEnvironmentVariable('SC360_RAIZ', $raiz, 'User')
    Write-Host "Variable de usuario SC360_RAIZ = $raiz (reiniciar KNIME para que la lea)" -ForegroundColor Green
}
$env:SC360_RAIZ = $raiz
Write-Host 'Entorno preparado.' -ForegroundColor Green
