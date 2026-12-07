#requires -Version 7
<#
  Verifica los servicios REST del módulo SmartCommerce 360 en Odoo 16:
  autenticación por sesión, paginación completa (offset/limit), totales esperados,
  unicidad de claves de negocio, integridad referencial y tratamiento de errores.
  Uso: pwsh scripts/02_verificar_api_odoo.ps1 [-Limite 2000]
  Evidencia: evidencias/fase1/verificacion_api.txt
#>
param([ValidateRange(1, 2000)][int]$Limite = 2000)
$ErrorActionPreference = 'Stop'
$raiz = Split-Path -Parent $PSScriptRoot
$cfg = @{}
foreach ($l in Get-Content -LiteralPath (Join-Path $raiz '.env')) { if ($l -match '^\s*([A-Za-z0-9_]+)\s*=(.*)$') { $cfg[$Matches[1]] = $Matches[2].Trim() } }
$base = $cfg['ODOO_URL'].TrimEnd('/')
$api  = "$base/smartcommerce/api"

# Autenticación por sesión
$body = @{ jsonrpc = '2.0'; method = 'call'; params = @{ db = $cfg['ODOO_DB']; login = $cfg['ODOO_USER']; password = $cfg['ODOO_PASSWORD'] } } | ConvertTo-Json -Depth 5
$auth = Invoke-RestMethod -Uri "$base/web/session/authenticate" -Method Post -ContentType 'application/json' -Body $body -SessionVariable sesion
if (-not $auth.result.uid) { throw "Autenticación fallida: $($auth.error.data.message)" }

# Extracción paginada
$esperado = [ordered]@{ clientes = 500; categorias = 10; productos = 100; sucursales = 4; inventario = 400; ventas = 3000; detalles = 9000 }
$claves = @{ clientes = @('id_cliente'); categorias = @('id_categoria'); productos = @('id_producto'); sucursales = @('id_sucursal'); inventario = @('id_producto', 'id_sucursal'); ventas = @('id_venta'); detalles = @('id_detalle') }
$datos = @{}
$entidades = foreach ($e in $esperado.Keys) {
    $sw = [System.Diagnostics.Stopwatch]::StartNew()
    $filas = [System.Collections.Generic.List[object]]::new()
    $offset = 0; $paginas = 0; $total = 0
    do {
        $r = Invoke-RestMethod -Uri "${api}/${e}?offset=$offset&limit=$Limite" -WebSession $sesion
        $paginas++; $total = [int]$r.total
        foreach ($x in @($r.data)) { if ($null -ne $x) { $filas.Add($x) } }
        $offset += $Limite
    } while ($offset -lt $total)
    $datos[$e] = $filas
    $unicas = [System.Collections.Generic.HashSet[string]]::new()
    foreach ($x in $filas) { [void]$unicas.Add((($claves[$e] | ForEach-Object { $x.$_ }) -join '|')) }
    $ok = ($total -eq $esperado[$e]) -and ($filas.Count -eq $total) -and ($unicas.Count -eq $filas.Count)
    [pscustomobject]@{
        Entidad      = $e
        Esperado     = $esperado[$e]
        TotalApi     = $total
        Extraidos    = $filas.Count
        Paginas      = $paginas
        ClavesUnicas = $unicas.Count
        Segundos     = [math]::Round($sw.Elapsed.TotalSeconds, 2)
        Estado       = $(if ($ok) { 'OK' } else { 'FALLA' })
        Campos       = $(if ($filas.Count) { $filas[0].PSObject.Properties.Name -join ', ' } else { '' })
    }
}

# Integridad referencial (relaciones lógicas por código de negocio)
$relaciones = @(
    @('ventas', 'id_cliente', 'clientes', 'id_cliente'),
    @('ventas', 'id_sucursal', 'sucursales', 'id_sucursal'),
    @('detalles', 'id_venta', 'ventas', 'id_venta'),
    @('detalles', 'id_producto', 'productos', 'id_producto'),
    @('productos', 'id_categoria', 'categorias', 'id_categoria'),
    @('inventario', 'id_producto', 'productos', 'id_producto'),
    @('inventario', 'id_sucursal', 'sucursales', 'id_sucursal')
)
$integridad = foreach ($rl in $relaciones) {
    $padre = [System.Collections.Generic.HashSet[string]]::new([string[]]@($datos[$rl[2]] | ForEach-Object { $_.($rl[3]) }))
    $hijos = @($datos[$rl[0]] | ForEach-Object { $_.($rl[1]) })
    $huerfanos = @($hijos | Where-Object { -not $padre.Contains([string]$_) }).Count
    [pscustomobject]@{ Relacion = "$($rl[0]).$($rl[1]) -> $($rl[2]).$($rl[3])"; Registros = $hijos.Count; Huerfanos = $huerfanos; Estado = $(if ($huerfanos -eq 0) { 'OK' } else { 'FALLA' }) }
}
$clientesConVentas = @($datos['ventas'] | ForEach-Object { $_.id_cliente } | Sort-Object -Unique).Count
$fechas = @($datos['ventas'] | ForEach-Object { "$($_.fecha)" } | Sort-Object)
$rangoFechas = if ($fechas) { "$($fechas[0]) a $($fechas[-1])" } else { 'sin ventas' }

# Tratamiento de errores
function Probar([string]$prueba, [string]$url, [int]$codigo) {
    $resp = Invoke-WebRequest -Uri $url -WebSession $sesion -SkipHttpErrorCheck -TimeoutSec 30
    $msg = try { "$(($resp.Content | ConvertFrom-Json).error)" } catch { '' }
    [pscustomobject]@{ Prueba = $prueba; Esperado = "HTTP $codigo"; Obtenido = "HTTP $([int]$resp.StatusCode)"; Mensaje = $msg; Estado = $(if ([int]$resp.StatusCode -eq $codigo) { 'OK' } else { 'FALLA' }) }
}
$errores = @(
    (Probar 'Entidad inexistente' "$api/inexistente" 404),
    (Probar 'limit fuera de rango (5000)' "$api/clientes?limit=5000" 400),
    (Probar 'offset negativo' "$api/clientes?offset=-1" 400),
    (Probar 'limit no numérico' "$api/clientes?limit=abc" 400)
)
$anon = Invoke-WebRequest -Uri "$api/clientes?limit=1" -SkipHttpErrorCheck -TimeoutSec 30
$rutaFinal = "$($anon.BaseResponse.RequestMessage.RequestUri.AbsolutePath)"
$tipoAnon = "$($anon.Headers['Content-Type'])"
$errores += [pscustomobject]@{
    Prueba = 'Sin sesión'; Esperado = 'Sin datos (redirige a /web/login)'; Obtenido = "HTTP $([int]$anon.StatusCode) -> $rutaFinal"; Mensaje = ''
    Estado = $(if ($tipoAnon -notmatch 'json') { 'OK' } else { 'FALLA' })
}

# Evidencia
$ok = -not (@($entidades) + @($integridad) + @($errores) | Where-Object { $_.Estado -ne 'OK' })
$txt = @(
    "=== VERIFICACION API ODOO - $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') ===",
    "Servidor: $base | Base: $($cfg['ODOO_DB']) | Odoo $($auth.result.server_version) | limit=$Limite",
    '', '--- ENTIDADES ---',
    ($entidades | Format-Table Entidad, Esperado, TotalApi, Extraidos, Paginas, ClavesUnicas, Segundos, Estado -AutoSize | Out-String -Width 200).Trim(),
    '', '--- CAMPOS DEVUELTOS ---'
) + @($entidades | ForEach-Object { "$($_.Entidad): $($_.Campos)" }) + @(
    '', '--- INTEGRIDAD REFERENCIAL ---',
    ($integridad | Format-Table -AutoSize | Out-String -Width 200).Trim(),
    "Clientes con ventas en Odoo: $clientesConVentas | Rango de fechas de ventas: $rangoFechas",
    '', '--- TRATAMIENTO DE ERRORES ---',
    ($errores | Format-Table -AutoSize | Out-String -Width 200).Trim(),
    '', "RESULTADO: $(if ($ok) { 'TODO OK' } else { 'HAY FALLAS' })"
)
$evDir = Join-Path $raiz 'evidencias\fase1'
New-Item -ItemType Directory -Path $evDir -Force | Out-Null
($txt -join "`n") | Set-Content -LiteralPath (Join-Path $evDir 'verificacion_api.txt') -Encoding utf8NoBOM
Write-Host ($txt -join "`n")

[pscustomobject]@{
    Ok = $ok; Version = $auth.result.server_version; Limite = $Limite
    Entidades = $entidades; Integridad = $integridad; Errores = $errores
    ClientesConVentas = $clientesConVentas; RangoFechas = $rangoFechas
}
if (-not $ok) { exit 1 }
