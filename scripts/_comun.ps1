# Funciones compartidas de SmartCommerce 360.
# Uso dentro de un script:  . (Join-Path $PSScriptRoot '_comun.ps1')

function Get-Sc360Raiz { Split-Path -Parent $PSScriptRoot }

function Get-Sc360Config {
    $ruta = Join-Path (Get-Sc360Raiz) '.env'
    if (-not (Test-Path -LiteralPath $ruta)) { throw 'Falta .env: ejecutar pwsh scripts/00_preparar_entorno.ps1' }
    $cfg = @{}
    foreach ($l in Get-Content -LiteralPath $ruta) { if ($l -match '^\s*([A-Za-z0-9_]+)\s*=(.*)$') { $cfg[$Matches[1]] = $Matches[2].Trim() } }
    $cfg
}

# Ejecuta una consulta (-Consulta) o un archivo (-Archivo) con sqlcmd y autenticación de Windows.
# Sin -ConEncabezados devuelve filas sin encabezado con columnas separadas por '|'.
function Invoke-Sc360Sql {
    param([string]$Base = 'master', [string]$Consulta, [string]$Archivo, [hashtable]$Variables = @{}, [switch]$ConEncabezados)
    $cfg = Get-Sc360Config
    if ($null -eq $script:Sc360UsaC) { $script:Sc360UsaC = ((& sqlcmd -? 2>&1 | Out-String) -cmatch '\[-C') }
    $a = [System.Collections.Generic.List[string]]::new()
    if ($script:Sc360UsaC) { $a.Add('-C') }
    $a.AddRange([string[]]@('-S', $cfg['SQL_SERVER'], '-E', '-d', $Base, '-b', '-I', '-f', '65001'))
    if ($ConEncabezados) { $a.AddRange([string[]]@('-W', '-s', ' | ')) } else { $a.AddRange([string[]]@('-W', '-s', '|', '-h', '-1')) }
    foreach ($k in $Variables.Keys) { $a.Add('-v'); $a.Add("$k=$($Variables[$k])") }
    if ($Archivo) { $a.Add('-i'); $a.Add($Archivo) }
    else { $a.Add('-Q'); $a.Add('SET NOCOUNT ON; ' + ($Consulta -replace '\s*\r?\n\s*', ' ')) }
    $o = & sqlcmd @a 2>&1
    if ($LASTEXITCODE -ne 0) { throw "sqlcmd falló ($LASTEXITCODE): $((@($o) | Select-Object -Last 8) -join ' ')" }
    @($o | ForEach-Object { "$_" })
}

function Get-Sc360SqlValor {
    param([string]$Base = 'master', [string]$Consulta)
    "$(Invoke-Sc360Sql -Base $Base -Consulta $Consulta | Where-Object { $_.Trim() } | Select-Object -First 1)".Trim()
}

# Inicia sesión en Odoo (JSON-RPC) y devuelve la conexión con la cookie de sesión.
function Connect-Sc360Odoo {
    $cfg = Get-Sc360Config
    $base = $cfg['ODOO_URL'].TrimEnd('/')
    $body = @{ jsonrpc = '2.0'; method = 'call'; params = @{ db = $cfg['ODOO_DB']; login = $cfg['ODOO_USER']; password = $cfg['ODOO_PASSWORD'] } } | ConvertTo-Json -Depth 5
    $auth = Invoke-RestMethod -Uri "$base/web/session/authenticate" -Method Post -ContentType 'application/json' -Body $body -SessionVariable sesion -TimeoutSec 30
    if (-not $auth.result.uid) { throw "Autenticación en Odoo fallida: $($auth.error.data.message)" }
    [pscustomobject]@{ Base = $base; Sesion = $sesion; Version = $auth.result.server_version }
}

# Lee una entidad completa de la API del módulo usando paginación offset/limit.
function Get-Sc360OdooEntidad {
    param($Conexion, [string]$Entidad, [ValidateRange(1, 2000)][int]$Limite = 2000)
    $filas = [System.Collections.Generic.List[object]]::new()
    $offset = 0
    do {
        $r = Invoke-RestMethod -Uri "$($Conexion.Base)/smartcommerce/api/${Entidad}?offset=$offset&limit=$Limite" -WebSession $Conexion.Sesion -TimeoutSec 60
        foreach ($x in @($r.data)) { if ($null -ne $x) { $filas.Add($x) } }
        $offset += $Limite
    } while ($offset -lt [int]$r.total)
    $filas.ToArray()
}

# Devuelve el resultado de una consulta como objetos (ODBC Driver for SQL Server, autenticación de Windows).
function Get-Sc360SqlTabla {
    param([string]$Base, [string]$Consulta)
    $cfg = Get-Sc360Config
    $drv = if ($cfg['SQL_DRIVER']) { $cfg['SQL_DRIVER'] } else { 'ODBC Driver 18 for SQL Server' }
    $cs = "Driver={$drv};Server=$($cfg['SQL_SERVER']);Database=$Base;Trusted_Connection=yes;TrustServerCertificate=yes;"
    $cn = [System.Data.Odbc.OdbcConnection]::new($cs)
    try {
        $cn.Open()
        $da = [System.Data.Odbc.OdbcDataAdapter]::new($Consulta, $cn)
        $dt = [System.Data.DataTable]::new()
        [void]$da.Fill($dt)
        $cols = @($dt.Columns | ForEach-Object ColumnName)
        foreach ($r in $dt.Rows) { $o = [ordered]@{}; foreach ($c in $cols) { $o[$c] = if ($r[$c] -is [System.DBNull]) { $null } else { $r[$c] } }; [pscustomobject]$o }
    } finally { $cn.Dispose() }
}
