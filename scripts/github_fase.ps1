#requires -Version 7
<#
  Mantenimiento del tablero GitHub del proyecto (uso del autor del repositorio).
  - Cierra el issue de la fase completada con referencia al último commit
  - Asegura que todos los issues de fase estén en el tablero
  - Estados: issue cerrado -> Done; fase iniciada -> In Progress; resto -> Todo
  Uso: pwsh scripts/github_fase.ps1 -Completar 1 -Iniciar 2
#>
param(
    [int]$Completar = -1,
    [int]$Iniciar = -1,
    [string]$Repo = 'edCodee/smartcommerce-360',
    [string]$Tablero = 'SmartCommerce 360'
)
$ErrorActionPreference = 'Stop'
function GhRun { $o = & gh.exe @args; if ($LASTEXITCODE -ne 0) { throw "gh $($args -join ' ') falló (código $LASTEXITCODE)" }; $o }
function NumFase([string]$t) { if ($t -match '^Fase (\d+) ') { [int]$Matches[1] } else { -1 } }

$encPrevio = [Console]::OutputEncoding
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
try {
    $owner = $Repo.Split('/')[0]
    $issues = @(GhRun issue list --repo $Repo --state all --limit 100 --label fase --json 'number,title,state,url' | ConvertFrom-Json)

    if ($Completar -ge 0) {
        $i = $issues | Where-Object { (NumFase $_.title) -eq $Completar } | Select-Object -First 1
        if (-not $i) { throw "No existe el issue de la Fase $Completar" }
        if ($i.state -eq 'OPEN') {
            $commit = git -C (Split-Path -Parent $PSScriptRoot) log -1 --format=%h
            GhRun issue close $i.number --repo $Repo --comment "Completada en el commit $commit." | Out-Null
            $i.state = 'CLOSED'
            Write-Host "Issue de la Fase $Completar cerrado (commit $commit)" -ForegroundColor Green
        }
    }

    $p = (GhRun project list --owner $owner --format json --limit 100 | ConvertFrom-Json).projects | Where-Object { $_.title -eq $Tablero } | Select-Object -First 1
    if (-not $p) { throw "No existe el tablero '$Tablero'" }
    $listar = { (GhRun project item-list $p.number --owner $owner --format json --limit 200 | ConvertFrom-Json).items }
    $items = & $listar
    $urls = @($items | ForEach-Object { $_.content.url })
    $faltantes = @($issues | Where-Object { $urls -notcontains $_.url })
    foreach ($i in $faltantes) { GhRun project item-add $p.number --owner $owner --url $i.url | Out-Null }
    if ($faltantes) { Write-Host "Tarjetas agregadas al tablero: $($faltantes.Count)" -ForegroundColor Green; Start-Sleep -Seconds 3; $items = & $listar }

    $campo = (GhRun project field-list $p.number --owner $owner --format json | ConvertFrom-Json).fields | Where-Object { $_.name -eq 'Status' }
    $opcion = @{}; foreach ($o in $campo.options) { $opcion[$o.name] = $o.id }
    $estadoIssue = @{}; foreach ($i in $issues) { $estadoIssue[$i.url] = $i.state }

    $tabla = foreach ($it in $items) {
        $n = NumFase $it.content.title
        if ($n -lt 0) { continue }
        $deseado = if ($estadoIssue[$it.content.url] -eq 'CLOSED') { 'Done' } elseif ($n -eq $Iniciar -or $it.status -eq 'In Progress') { 'In Progress' } else { 'Todo' }
        if ($it.status -ne $deseado -and $opcion[$deseado]) {
            GhRun project item-edit --id $it.id --project-id $p.id --field-id $campo.id --single-select-option-id $opcion[$deseado] | Out-Null
        }
        [pscustomobject]@{ Fase = $n; Titulo = $it.content.title; Estado = $deseado }
    }
    Write-Host "Tablero: $($p.url) ($(@($tabla).Count) tarjetas)" -ForegroundColor Green
    $tabla | Sort-Object Fase
} finally { [Console]::OutputEncoding = $encPrevio }
