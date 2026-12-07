#requires -Version 7
<#
  Actualiza la copia local con los últimos cambios del repositorio y re-prepara el entorno.
  Uso: pwsh scripts/actualizar.ps1
#>
$ErrorActionPreference = 'Stop'
$raiz = Split-Path -Parent $PSScriptRoot
Push-Location $raiz
try {
    if (git status --porcelain --untracked-files=no) { throw 'Hay cambios locales en archivos versionados. Usa git stash o descártalos antes de actualizar.' }
    git pull --ff-only
    if ($LASTEXITCODE -ne 0) { throw 'git pull falló.' }
    & (Join-Path $PSScriptRoot '00_preparar_entorno.ps1')
    Write-Host "Actualizado a: $(git log -1 --oneline)" -ForegroundColor Green
} finally { Pop-Location }
