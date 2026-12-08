#requires -Version 7
<#
  Cambia el estado de una fase en la tabla "Estado de fases" del README, sin depender del espaciado
  de las columnas, y vuelve a alinear las tablas.
  Uso: pwsh scripts/estado_readme.ps1 -Fase 6 -Estado Completa
#>
param([Parameter(Mandatory = $true)][int]$Fase, [Parameter(Mandatory = $true)][ValidateSet('Pendiente', 'En curso', 'Completa')][string]$Estado)
$ErrorActionPreference = 'Stop'
$raiz = Split-Path -Parent $PSScriptRoot
$readme = Join-Path $raiz 'README.md'
$lineas = @(Get-Content -LiteralPath $readme -Encoding utf8)
$cambios = 0
for ($i = 0; $i -lt $lineas.Count; $i++) {
    if ($lineas[$i] -match "^\|\s*$Fase\s*\|[^|]+\|\s*(Pendiente|En curso|Completa)\s*\|\s*$") {
        $lineas[$i] = [regex]::Replace($lineas[$i], '\|\s*(Pendiente|En curso|Completa)\s*\|\s*$', "| $Estado |")
        $cambios++
    }
}
if ($cambios -ne 1) { throw "Se esperaba exactamente una fila de estado para la fase $Fase y se encontraron $cambios" }
Set-Content -LiteralPath $readme -Value $lineas -Encoding utf8NoBOM
& (Join-Path $PSScriptRoot 'formatear_md.ps1') -Rutas $readme | Out-Null
Write-Host "README: fase $Fase -> $Estado" -ForegroundColor Green
