#requires -Version 7
<#
  Alinea las tablas Markdown (todas las columnas con el mismo ancho) para que los documentos se lean ordenados
  también como texto plano, no solo en GitHub. No modifica bloques de código ni diagramas (```).
  Uso: pwsh scripts/formatear_md.ps1                 (docs/*.md y README.md)
       pwsh scripts/formatear_md.ps1 -Rutas archivo.md
#>
param([string[]]$Rutas)
$ErrorActionPreference = 'Stop'
$raiz = Split-Path -Parent $PSScriptRoot
if (-not $Rutas) { $Rutas = @(Get-ChildItem -LiteralPath (Join-Path $raiz 'docs') -Filter '*.md' | ForEach-Object FullName) + (Join-Path $raiz 'README.md') }

function Celdas([string]$linea) {
    $t = $linea.Trim()
    if ($t.StartsWith('|')) { $t = $t.Substring(1) }
    if ($t.EndsWith('|') -and -not $t.EndsWith('\|')) { $t = $t.Substring(0, $t.Length - 1) }
    , @([regex]::Split($t, '(?<!\\)\|') | ForEach-Object { $_.Trim() })
}
function EsSeparador($celdas) { @($celdas | Where-Object { $_ -notmatch '^:?-{3,}:?$' }).Count -eq 0 }
function Formatear([string[]]$bloque) {
    $filas = @(foreach ($b in $bloque) { , (Celdas $b) })
    $n = ($filas | ForEach-Object { $_.Count } | Measure-Object -Maximum).Maximum
    $anchos = for ($j = 0; $j -lt $n; $j++) {
        $m = ($filas | Where-Object { -not (EsSeparador $_) } | ForEach-Object { if ($j -lt $_.Count) { $_[$j].Length } else { 0 } } | Measure-Object -Maximum).Maximum
        [math]::Max(3, [int]$m)
    }
    foreach ($f in $filas) {
        $sep = EsSeparador $f
        $partes = for ($j = 0; $j -lt $n; $j++) {
            if ($sep) { '-' * $anchos[$j] } else { $(if ($j -lt $f.Count) { $f[$j] } else { '' }).PadRight($anchos[$j]) }
        }
        '| ' + ($partes -join ' | ') + ' |'
    }
}

foreach ($ruta in $Rutas) {
    if (-not (Test-Path -LiteralPath $ruta)) { continue }
    $lineas = @(Get-Content -LiteralPath $ruta -Encoding utf8)
    $salida = [System.Collections.Generic.List[string]]::new()
    $enCodigo = $false
    $bloque = [System.Collections.Generic.List[string]]::new()
    foreach ($l in ($lineas + @('<<FIN>>'))) {
        if ($l -match '^\s*```') { $enCodigo = -not $enCodigo }
        if (-not $enCodigo -and $l -match '^\s*\|') { $bloque.Add($l); continue }
        if ($bloque.Count) { foreach ($f in (Formatear $bloque.ToArray())) { $salida.Add($f) }; $bloque.Clear() }
        if ($l -ne '<<FIN>>') { $salida.Add($l) }
    }
    Set-Content -LiteralPath $ruta -Value $salida -Encoding utf8NoBOM
    Write-Host "Tablas alineadas: $ruta" -ForegroundColor Green
}
