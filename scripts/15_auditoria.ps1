#requires -Version 7
<#
  Fase 11 - Auditoría de entregables e higiene del repositorio.
  Compara lo publicado en git con los entregables del enunciado y verifica: contenido de los CSV,
  fuentes originales intactas, ausencia de secretos (historial completo y archivos comprimidos),
  ausencia de artefactos generados, documentación, evidencias, README y sincronización con GitHub.
  Uso: pwsh scripts/15_auditoria.ps1
  Evidencia: evidencias/fase11/auditoria.txt
#>
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '_comun.ps1')
$raiz  = Get-Sc360Raiz
$cfg   = Get-Sc360Config
$evDir = Join-Path $raiz 'evidencias\fase11'
New-Item -ItemType Directory -Path $evDir -Force | Out-Null
$controles = [System.Collections.Generic.List[object]]::new()
function Agregar([string]$grupo, [string]$control, $esperado, $obtenido, [string]$estado = '') {
    if (-not $estado) { $estado = if ("$esperado" -eq "$obtenido") { 'OK' } else { 'FALLA' } }
    $controles.Add([pscustomobject]@{ Grupo = $grupo; Control = $control; Esperado = "$esperado"; Obtenido = "$obtenido"; Estado = $estado })
}

Push-Location $raiz
try {
    $estadoInicial = @(git status --porcelain)
    git fetch -q origin 2>$null
    $rastreados = @(git -c core.quotepath=off ls-files)
    function Coinciden([string[]]$patrones) {
        $r = foreach ($f in $rastreados) { foreach ($p in $patrones) { if ($f -like $p) { $f; break } } }
        @($r)
    }

    # 1. Entregables del enunciado
    $entregables = @(
        ,@('Módulo Odoo original y Docker Compose', @('fuentes/modulo_odoo/*', 'odoo/docker-compose.yml'), 2)
        ,@('Scripts SQL de la base operacional', @('fuentes/generados/ventas_sqlserver.sql', 'sql/operacional/*.sql'), 3)
        ,@('CSV originales (histórico y tendencias)', @('fuentes/generados/ventas_historicas.csv', 'fuentes/generados/tendencias.csv'), 2)
        ,@('CSV procesados', @('datos/procesados/*.csv'), 2)
        ,@('Registros rechazados y duplicados', @('datos/rechazados/*.csv'), 2)
        ,@('Scripts de staging', @('sql/staging/*.sql'), 4)
        ,@('Flujo KNIME', @('knime/*.knwf'), 1)
        ,@('Proyecto SSIS', @('ssis/*.sln', 'ssis/*/*.dtproj', 'ssis/*/*.dtsx'), 3)
        ,@('Scripts del Data Warehouse', @('sql/dw/*.sql'), 11)
        ,@('Procedimientos almacenados', @('sql/procedimientos/*.sql'), 4)
        ,@('Power BI (.pbix y proyecto .pbip)', @('powerbi/*.pbix', 'powerbi/*.pbip'), 2)
        ,@('Código Python de K-Means', @('ml/*.py', 'ml/requirements*.txt', 'sql/ml/*.sql'), 3)
        ,@('API REST', @('api/app/*.py', 'api/requirements*.txt', 'api/ejecutar.py', 'sql/api/*.sql', 'docs/api/openapi.json'), 10)
        ,@('Proyecto Flutter', @('app/pubspec.yaml', 'app/lib/*.dart', 'app/test/*.dart'), 10)
        ,@('Scripts de automatización', @('scripts/*.ps1'), 15)
        ,@('README', @('README.md'), 1)
        ,@('Documentación por fase', @('docs/0*.md', 'docs/1*.md'), 11)
        ,@('Informe técnico', @('docs/informe*'), 1)
    )
    $inventario = [System.Collections.Generic.List[object]]::new()
    foreach ($e in $entregables) {
        $arch = Coinciden $e[1]
        $estado = if ($arch.Count -ge $e[2]) { 'OK' } elseif ($e[0] -like 'Informe*') { 'PENDIENTE' } else { 'FALTA' }
        $inventario.Add([pscustomobject]@{ Entregable = $e[0]; Archivos = $arch.Count; Minimo = $e[2]; Ejemplo = ($arch | Select-Object -First 1); Estado = $estado })
    }

    # 2. Contenido de los CSV y fuentes originales
    function Filas([string]$rel) {
        $p = Join-Path $raiz $rel
        if (-not (Test-Path -LiteralPath $p)) { return 'no existe' }
        (@(Get-Content -LiteralPath $p -Encoding utf8) | Where-Object { $_ -match '\S' }).Count - 1
    }
    foreach ($csv in @(
        ,@('fuentes/generados/ventas_historicas.csv', 5000)
        ,@('fuentes/generados/tendencias.csv', 50)
        ,@('datos/procesados/ventas_historicas_procesado.csv', 4650)
        ,@('datos/procesados/tendencias_procesado.csv', 44)
        ,@('datos/rechazados/rechazos.csv', 254)
        ,@('datos/rechazados/duplicados.csv', 102)
    )) { Agregar 'Datos' "Filas de $($csv[0])" $csv[1] (Filas $csv[0]) }
    try {
        $h = (& (Join-Path $PSScriptRoot 'hash_fuentes.ps1') -Verificar *>&1 | Out-String)
        Agregar 'Datos' 'Fuentes originales intactas (SHA256)' 'SI' $(if ($h -match 'intactos') { 'SI' } else { 'NO' })
    } catch { Agregar 'Datos' 'Fuentes originales intactas (SHA256)' 'SI' "NO ($($_.Exception.Message))" }

    # 3. Seguridad
    Agregar 'Seguridad' '.env publicado en git' 'NO' $(if ($rastreados -contains '.env') { 'SI' } else { 'NO' })
    $secretos = @($cfg.Keys | Where-Object { $_ -like '*PASSWORD*' -and $cfg[$_] } | ForEach-Object { $cfg[$_] })
    $commits = @(git rev-list --all)
    $enHead = 0; $enHist = 0
    foreach ($s in $secretos) {
        $enHead += @(git grep -F -l -e $s HEAD 2>$null).Count
        $enHist += @(git grep -F -l -e $s @commits 2>$null).Count
    }
    Agregar 'Seguridad' "Contraseñas del .env ($($secretos.Count)) en la versión actual" 0 $enHead
    Agregar 'Seguridad' "Contraseñas del .env en todo el historial ($($commits.Count) commits)" 0 $enHist
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $enZip = 0; $zips = @($rastreados | Where-Object { $_ -like '*.knwf' -or $_ -like '*.pbix' })
    foreach ($z in $zips) {
        $zip = [System.IO.Compression.ZipFile]::OpenRead((Join-Path $raiz $z))
        try {
            foreach ($en in $zip.Entries) {
                if ($en.Length -eq 0 -or $en.Length -gt 50MB) { continue }
                $sr = [System.IO.StreamReader]::new($en.Open())
                try { $txt = $sr.ReadToEnd() } finally { $sr.Dispose() }
                foreach ($s in $secretos) { if ($txt.Contains($s)) { $enZip++ } }
            }
        } finally { $zip.Dispose() }
    }
    Agregar 'Seguridad' "Contraseñas dentro de archivos comprimidos ($($zips.Count): .knwf y .pbix)" 0 $enZip
    if (Get-Command gitleaks -ErrorAction SilentlyContinue) {
        & gitleaks git $raiz --no-banner --redact 2>&1 | Out-Null
        Agregar 'Seguridad' 'Gitleaks sobre todo el historial de git (código de salida)' 0 $LASTEXITCODE
    } else { Agregar 'Seguridad' 'Gitleaks sobre todo el historial de git' 'instalado' 'no instalado' 'INFO' }

    # 4. Higiene del repositorio
    $prohibidos = Coinciden @('*.venv/*', '*__pycache__*', 'ssis/*/bin/*', 'ssis/*/obj/*', 'app/build/*', 'app/.dart_tool/*', 'knime/workspace/*', '*cache.abf', '*localSettings.json', '*.user', '*.suo')
    Agregar 'Higiene' 'Artefactos generados publicados (.venv, bin, obj, build, caché, archivos de usuario)' 0 $prohibidos.Count
    $tam = @($rastreados | ForEach-Object {
        $p = Join-Path $raiz $_
        if (Test-Path -LiteralPath $p -PathType Leaf) { [pscustomobject]@{ Archivo = $_; MB = [math]::Round((Get-Item -LiteralPath $p).Length / 1MB, 2) } }
    } | Sort-Object MB -Descending)
    Agregar 'Higiene' 'Archivos mayores a 50 MB' 0 @($tam | Where-Object MB -gt 50).Count
    Agregar 'Higiene' 'Archivos publicados / tamaño total' 'INFO' "$($rastreados.Count) archivos / $([math]::Round(($tam | Measure-Object MB -Sum).Sum, 1)) MB" 'INFO'

    # 5. Documentación, evidencias y README
    $sinMarcar = @(Get-ChildItem -LiteralPath (Join-Path $raiz 'docs') -Filter '*.md' | Select-String -Pattern '^\s*- \[ \]')
    Agregar 'Documentación' 'Criterios de cierre sin marcar en docs/' 0 $sinMarcar.Count
    $sinEv = @(0..10 | Where-Object { $n = $_; -not ($rastreados | Where-Object { $_ -like "evidencias/fase$n/*" } | Select-Object -First 1) })
    Agregar 'Documentación' 'Fases 0 a 10 con evidencia publicada' 'todas' $(if ($sinEv.Count) { "faltan: $($sinEv -join ', ')" } else { 'todas' })
    $readme = Get-Content -LiteralPath (Join-Path $raiz 'README.md') -Raw
    $scriptsNum = @($rastreados | Where-Object { $_ -match '^scripts/\d{2}_.+\.ps1$' -and $_ -notmatch '/15_auditoria' } | ForEach-Object { ($_ -split '/')[-1] })
    $noRef = @($scriptsNum | Where-Object { $readme -notmatch [regex]::Escape($_) })
    Agregar 'README' "Scripts numerados citados ($($scriptsNum.Count))" 'todos' $(if ($noRef.Count) { "$($noRef.Count) sin citar: $(($noRef | Select-Object -First 3) -join ', ')$(if ($noRef.Count -gt 3) { ' ...' })" } else { 'todos' }) $(if ($noRef.Count) { 'PENDIENTE' } else { 'OK' })
    $docsNum = @($rastreados | Where-Object { $_ -match '^docs/\d{2}_.+\.md$' } | ForEach-Object { ($_ -split '/')[-1] })
    $noRefD = @($docsNum | Where-Object { $readme -notmatch [regex]::Escape($_) })
    Agregar 'README' "Documentos de fase citados ($($docsNum.Count))" 'todos' $(if ($noRefD.Count) { "$($noRefD.Count) sin citar: $(($noRefD | Select-Object -First 3) -join ', ')$(if ($noRefD.Count -gt 3) { ' ...' })" } else { 'todos' }) $(if ($noRefD.Count) { 'PENDIENTE' } else { 'OK' })

    # 6. Git y GitHub
    Agregar 'Git' 'Árbol de trabajo limpio al iniciar la auditoría' 0 $estadoInicial.Count
    $ab = ((git rev-list --left-right --count 'origin/main...HEAD' 2>$null) -split '\s+')
    Agregar 'Git' 'Rama main sincronizada con GitHub (atrás/adelante)' '0/0' "$($ab[0])/$($ab[1])"
    Agregar 'Git' 'Tag v1.0-base' 'existe' $(if (git tag -l 'v1.0-base') { 'existe' } else { 'no existe' }) $(if (git tag -l 'v1.0-base') { 'OK' } else { 'PENDIENTE' })
    if (Get-Command gh -ErrorAction SilentlyContinue) {
        $repo = ((git remote get-url origin) -replace '^https://github\.com/', '' -replace '\.git$', '')
        $vis = (gh repo view $repo --json visibility -q .visibility 2>$null)
        Agregar 'GitHub' "Visibilidad de $repo" 'PUBLIC' $vis
        $iss = @(gh issue list --repo $repo --state all --limit 50 --json number,title,state 2>$null | ConvertFrom-Json | Where-Object title -like 'Fase *')
        Agregar 'GitHub' 'Issues de fase (abiertos / cerrados)' 'INFO' "$(@($iss | Where-Object state -eq 'OPEN').Count) abiertos / $(@($iss | Where-Object state -eq 'CLOSED').Count) cerrados" 'INFO'
    }
} finally { Pop-Location }

$fallas = @($controles | Where-Object Estado -eq 'FALLA') + @($inventario | Where-Object Estado -eq 'FALTA')
$pendientes = @($controles | Where-Object Estado -eq 'PENDIENTE') + @($inventario | Where-Object Estado -eq 'PENDIENTE')
$w = 240
$txt = @(
    "=== AUDITORIA DEL REPOSITORIO - $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') ===",
    '', '--- ENTREGABLES DEL ENUNCIADO ---', ($inventario | Format-Table -AutoSize | Out-String -Width $w).Trim(),
    '', '--- CONTROLES ---', ($controles | Format-Table -AutoSize | Out-String -Width $w).Trim(),
    '', '--- ARCHIVOS MAS GRANDES ---', ($tam | Select-Object -First 5 | Format-Table -AutoSize | Out-String -Width $w).Trim(),
    '', "RESULTADO: $($fallas.Count) fallas, $($pendientes.Count) pendientes"
)
($txt -join "`n") | Set-Content -LiteralPath (Join-Path $evDir 'auditoria.txt') -Encoding utf8NoBOM
Write-Host ($txt -join "`n")
[pscustomobject]@{ Fallas = $fallas.Count; Pendientes = $pendientes.Count; Inventario = $inventario; Controles = $controles; Texto = ($txt -join "`n") }
