#requires -Version 7
<#
  Genera o verifica el manifiesto SHA256 de la carpeta fuentes/.
  Uso:  pwsh scripts/hash_fuentes.ps1            -> genera fuentes/SHA256SUMS.txt
        pwsh scripts/hash_fuentes.ps1 -Verificar -> comprueba que nada cambió
#>
param([switch]$Verificar)
$ErrorActionPreference = 'Stop'
$raiz       = Split-Path -Parent $PSScriptRoot
$fuentes    = Join-Path $raiz 'fuentes'
$manifiesto = Join-Path $fuentes 'SHA256SUMS.txt'

$actual = @(Get-ChildItem -LiteralPath $fuentes -Recurse -File -Force |
    Where-Object { $_.FullName -ne $manifiesto -and $_.Name -ne '.gitkeep' -and $_.FullName -notmatch '\\__pycache__\\' } |
    Sort-Object FullName |
    ForEach-Object {
        $rel = [System.IO.Path]::GetRelativePath($fuentes, $_.FullName) -replace '\\', '/'
        '{0}  {1}' -f (Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash.ToLower(), $rel
    })

if ($Verificar) {
    if (-not (Test-Path -LiteralPath $manifiesto)) { throw 'No existe fuentes/SHA256SUMS.txt; ejecutar primero sin -Verificar.' }
    $esperado = @(Get-Content -LiteralPath $manifiesto | Where-Object { $_.Trim() })
    $dif = Compare-Object -ReferenceObject $esperado -DifferenceObject $actual
    if ($dif) {
        $dif | ForEach-Object { '{0} {1}' -f $(if ($_.SideIndicator -eq '<=') { 'ESPERADO' } else { 'ACTUAL  ' }), $_.InputObject } | Write-Host -ForegroundColor Red
        throw 'Las fuentes originales fueron alteradas o hay archivos nuevos sin registrar.'
    }
    Write-Host "OK: $($actual.Count) archivos de fuentes/ intactos" -ForegroundColor Green
} else {
    $actual | Set-Content -LiteralPath $manifiesto -Encoding utf8NoBOM
    Write-Host "Manifiesto generado: $($actual.Count) archivos" -ForegroundColor Green
}
