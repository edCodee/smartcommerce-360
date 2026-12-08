#requires -Version 7
<#
  Genera la solución y el proyecto de Visual Studio (SSIS, modelo de implementación de proyecto) que contiene
  SC360_Carga_DW.dtsx, con el formato de Visual Studio 2026 + SQL Server Integration Services Projects 17
  (TargetServerVersion SQLServer2025, ProtectionLevel DontSaveSensitive).
  El manifiesto toma el ID, la VersionGUID y la descripción del paquete; conserva el ID del proyecto si ya existe.
  Uso: pwsh scripts/ssis/generar_proyecto_ssis.ps1   (lo invoca scripts/09_ssis.ps1 -Generar)
#>
$ErrorActionPreference = 'Stop'
$raiz    = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$dirSsis = Join-Path $raiz 'ssis'
$dirProy = Join-Path $dirSsis 'SC360_SSIS'
$paquete = Join-Path $dirProy 'SC360_Carga_DW.dtsx'
$suelto  = Join-Path $dirSsis 'SC360_Carga_DW.dtsx'
New-Item -ItemType Directory -Path $dirProy -Force | Out-Null
if (Test-Path -LiteralPath $suelto) { Move-Item -LiteralPath $suelto -Destination $paquete -Force }
if (-not (Test-Path -LiteralPath $paquete)) { throw "No existe $paquete (generarlo con pwsh scripts/09_ssis.ps1 -Generar)" }

$x  = [xml](Get-Content -LiteralPath $paquete -Raw)
$ns = 'www.microsoft.com/SqlServer/Dts'
$r  = $x.DocumentElement
$idPaquete   = $r.GetAttribute('DTSID', $ns)
$versionGuid = $r.GetAttribute('VersionGUID', $ns)
$nombre      = $r.GetAttribute('ObjectName', $ns)
$descripcion = [System.Security.SecurityElement]::Escape($r.GetAttribute('Description', $ns))
$proteccion  = $r.GetAttribute('ProtectionLevel', $ns); if (-not $proteccion) { $proteccion = '1' }
if ($proteccion -ne '0') { throw "El paquete debe tener ProtectionLevel=0 (DontSaveSensitive); tiene $proteccion" }

$dtproj = Join-Path $dirProy 'SC360_SSIS.dtproj'
$idProyecto = if (Test-Path -LiteralPath $dtproj) { [regex]::Match((Get-Content -LiteralPath $dtproj -Raw), 'SSIS:Name="ID">(\{[^}]+\})').Groups[1].Value } else { '' }
if (-not $idProyecto) { $idProyecto = '{' + [guid]::NewGuid().ToString() + '}' }
$fecha = (Get-Date).ToString('yyyy-MM-ddTHH:mm:ss.fffffffzzz')

$plantilla = @"
<?xml version="1.0" encoding="utf-8"?>
<Project xmlns:xsd="http://www.w3.org/2001/XMLSchema" xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance">
  <DeploymentModel>Project</DeploymentModel>
  <ProductVersion>17.0.1016.0</ProductVersion>
  <SchemaVersion>9.0.1.0</SchemaVersion>
  <State>{{STATE}}</State>
  <Database>
    <Name>SC360_SSIS.database</Name>
    <FullPath>SC360_SSIS.database</FullPath>
  </Database>
  <DataSources />
  <DataSourceViews />
  <DeploymentModelSpecificContent>
    <Manifest>
      <SSIS:Project SSIS:ProtectionLevel="DontSaveSensitive" xmlns:SSIS="www.microsoft.com/SqlServer/SSIS">
        <SSIS:Properties>
          <SSIS:Property SSIS:Name="ID">{{ID_PROYECTO}}</SSIS:Property>
          <SSIS:Property SSIS:Name="Name">SC360_SSIS</SSIS:Property>
          <SSIS:Property SSIS:Name="VersionMajor">1</SSIS:Property>
          <SSIS:Property SSIS:Name="VersionMinor">0</SSIS:Property>
          <SSIS:Property SSIS:Name="VersionBuild">0</SSIS:Property>
          <SSIS:Property SSIS:Name="VersionComments">
          </SSIS:Property>
          <SSIS:Property SSIS:Name="CreationDate">{{FECHA}}</SSIS:Property>
          <SSIS:Property SSIS:Name="CreatorName">{{CREADOR}}</SSIS:Property>
          <SSIS:Property SSIS:Name="CreatorComputerName">{{EQUIPO}}</SSIS:Property>
          <SSIS:Property SSIS:Name="Description">SmartCommerce 360 - Integración hacia el Data Warehouse</SSIS:Property>
          <SSIS:Property SSIS:Name="FormatVersion">1</SSIS:Property>
        </SSIS:Properties>
        <SSIS:Packages>
          <SSIS:Package SSIS:Name="SC360_Carga_DW.dtsx" SSIS:EntryPoint="1" />
        </SSIS:Packages>
        <SSIS:ConnectionManagers />
        <SSIS:DeploymentInfo>
          <SSIS:ProjectConnectionParameters />
          <SSIS:PackageInfo>
            <SSIS:PackageMetaData SSIS:Name="SC360_Carga_DW.dtsx">
              <SSIS:Properties>
                <SSIS:Property SSIS:Name="ID">{{ID_PAQUETE}}</SSIS:Property>
                <SSIS:Property SSIS:Name="Name">{{NOMBRE}}</SSIS:Property>
                <SSIS:Property SSIS:Name="VersionMajor">1</SSIS:Property>
                <SSIS:Property SSIS:Name="VersionMinor">0</SSIS:Property>
                <SSIS:Property SSIS:Name="VersionBuild">0</SSIS:Property>
                <SSIS:Property SSIS:Name="VersionComments">
                </SSIS:Property>
                <SSIS:Property SSIS:Name="VersionGUID">{{VERSION_GUID}}</SSIS:Property>
                <SSIS:Property SSIS:Name="PackageFormatVersion">8</SSIS:Property>
                <SSIS:Property SSIS:Name="Description">{{DESCRIPCION}}</SSIS:Property>
                <SSIS:Property SSIS:Name="ProtectionLevel">0</SSIS:Property>
              </SSIS:Properties>
              <SSIS:Parameters />
            </SSIS:PackageMetaData>
          </SSIS:PackageInfo>
        </SSIS:DeploymentInfo>
      </SSIS:Project>
    </Manifest>
  </DeploymentModelSpecificContent>
  <ControlFlowParts />
  <Miscellaneous />
  <Configurations>
    <Configuration>
      <Name>Development</Name>
      <Options>
        <OutputPath>bin</OutputPath>
        <ConnectionMappings />
        <ConnectionProviderMappings />
        <ConnectionSecurityMappings />
        <DatabaseStorageLocations />
        <TargetServerVersion>SQLServer2025</TargetServerVersion>
        <AzureMode>false</AzureMode>
        <LinkedAzureTenantId />
        <LinkedAzureAccountId />
        <LinkedAzureSSISIR />
        <LinkedAzureStorage />
        <RemoteExecutionFolder />
        <ParameterConfigurationValues />
      </Options>
    </Configuration>
  </Configurations>
</Project>
"@
# Información de control de código fuente vacía (idéntica a la que genera Visual Studio)
$state = '$base64$PFNvdXJjZUNvbnRyb2xJbmZvIHhtbG5zOnhzZD0iaHR0cDovL3d3dy53My5vcmcvMjAwMS9YTUxTY2hlbWEiIHhtbG5zOnhzaT0iaHR0cDovL3d3dy53My5vcmcvMjAwMS9YTUxTY2hlbWEtaW5zdGFuY2UiIHhtbG5zOmRkbDI9Imh0dHA6Ly9zY2hlbWFzLm1pY3Jvc29mdC5jb20vYW5hbHlzaXNzZXJ2aWNlcy8yMDAzL2VuZ2luZS8yIiB4bWxuczpkZGwyXzI9Imh0dHA6Ly9zY2hlbWFzLm1pY3Jvc29mdC5jb20vYW5hbHlzaXNzZXJ2aWNlcy8yMDAzL2VuZ2luZS8yLzIiIHhtbG5zOmRkbDEwMF8xMDA9Imh0dHA6Ly9zY2hlbWFzLm1pY3Jvc29mdC5jb20vYW5hbHlzaXNzZXJ2aWNlcy8yMDA4L2VuZ2luZS8xMDAvMTAwIiB4bWxuczpkZGwyMDA9Imh0dHA6Ly9zY2hlbWFzLm1pY3Jvc29mdC5jb20vYW5hbHlzaXNzZXJ2aWNlcy8yMDEwL2VuZ2luZS8yMDAiIHhtbG5zOmRkbDIwMF8yMDA9Imh0dHA6Ly9zY2hlbWFzLm1pY3Jvc29mdC5jb20vYW5hbHlzaXNzZXJ2aWNlcy8yMDEwL2VuZ2luZS8yMDAvMjAwIiB4bWxuczpkZGwzMDA9Imh0dHA6Ly9zY2hlbWFzLm1pY3Jvc29mdC5jb20vYW5hbHlzaXNzZXJ2aWNlcy8yMDExL2VuZ2luZS8zMDAiIHhtbG5zOmRkbDMwMF8zMDA9Imh0dHA6Ly9zY2hlbWFzLm1pY3Jvc29mdC5jb20vYW5hbHlzaXNzZXJ2aWNlcy8yMDExL2VuZ2luZS8zMDAvMzAwIiB4bWxuczpkZGw0MDA9Imh0dHA6Ly9zY2hlbWFzLm1pY3Jvc29mdC5jb20vYW5hbHlzaXNzZXJ2aWNlcy8yMDEyL2VuZ2luZS80MDAiIHhtbG5zOmRkbDQwMF80MDA9Imh0dHA6Ly9zY2hlbWFzLm1pY3Jvc29mdC5jb20vYW5hbHlzaXNzZXJ2aWNlcy8yMDEyL2VuZ2luZS80MDAvNDAwIiB4bWxuczpkZGw1MDA9Imh0dHA6Ly9zY2hlbWFzLm1pY3Jvc29mdC5jb20vYW5hbHlzaXNzZXJ2aWNlcy8yMDEzL2VuZ2luZS81MDAiIHhtbG5zOmRkbDUwMF81MDA9Imh0dHA6Ly9zY2hlbWFzLm1pY3Jvc29mdC5jb20vYW5hbHlzaXNzZXJ2aWNlcy8yMDEzL2VuZ2luZS81MDAvNTAwIiB4bWxuczpkd2Q9Imh0dHA6Ly9zY2hlbWFzLm1pY3Jvc29mdC5jb20vRGF0YVdhcmVob3VzZS9EZXNpZ25lci8xLjAiPg0KICA8RW5hYmxlZD5mYWxzZTwvRW5hYmxlZD4NCiAgPFByb2plY3ROYW1lPjwvUHJvamVjdE5hbWU+DQogIDxBdXhQYXRoPjwvQXV4UGF0aD4NCiAgPExvY2FsUGF0aD48L0xvY2FsUGF0aD4NCiAgPFByb3ZpZGVyPjwvUHJvdmlkZXI+DQo8L1NvdXJjZUNvbnRyb2xJbmZvPg=='
$contenido = $plantilla.Replace('{{STATE}}', $state).Replace('{{ID_PROYECTO}}', $idProyecto).Replace('{{FECHA}}', $fecha).
    Replace('{{CREADOR}}', "$env:COMPUTERNAME\$env:USERNAME").Replace('{{EQUIPO}}', $env:COMPUTERNAME).
    Replace('{{ID_PAQUETE}}', $idPaquete).Replace('{{NOMBRE}}', $nombre).Replace('{{VERSION_GUID}}', $versionGuid).Replace('{{DESCRIPCION}}', $descripcion)
Set-Content -LiteralPath $dtproj -Value $contenido -Encoding utf8BOM

$database = @"
<Database xmlns:xsd="http://www.w3.org/2001/XMLSchema" xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance" xmlns:ddl2="http://schemas.microsoft.com/analysisservices/2003/engine/2" xmlns:ddl2_2="http://schemas.microsoft.com/analysisservices/2003/engine/2/2" xmlns:ddl100_100="http://schemas.microsoft.com/analysisservices/2008/engine/100/100" xmlns:ddl200="http://schemas.microsoft.com/analysisservices/2010/engine/200" xmlns:ddl200_200="http://schemas.microsoft.com/analysisservices/2010/engine/200/200" xmlns:ddl300="http://schemas.microsoft.com/analysisservices/2011/engine/300" xmlns:ddl300_300="http://schemas.microsoft.com/analysisservices/2011/engine/300/300" xmlns:ddl400="http://schemas.microsoft.com/analysisservices/2012/engine/400" xmlns:ddl400_400="http://schemas.microsoft.com/analysisservices/2012/engine/400/400" xmlns:ddl500="http://schemas.microsoft.com/analysisservices/2013/engine/500" xmlns:ddl500_500="http://schemas.microsoft.com/analysisservices/2013/engine/500/500" xmlns:dwd="http://schemas.microsoft.com/DataWarehouse/Designer/1.0" dwd:design-time-name="$([guid]::NewGuid())" xmlns="http://schemas.microsoft.com/analysisservices/2003/engine">
  <ID>SC360_SSIS</ID>
  <Name>SC360_SSIS</Name>
  <CreatedTimestamp>0001-01-01T00:00:00Z</CreatedTimestamp>
  <LastSchemaUpdate>0001-01-01T00:00:00Z</LastSchemaUpdate>
  <LastProcessed>0001-01-01T00:00:00Z</LastProcessed>
  <State>Unprocessed</State>
  <LastUpdate>0001-01-01T00:00:00Z</LastUpdate>
  <DataSourceImpersonationInfo>
    <ImpersonationMode>Default</ImpersonationMode>
    <ImpersonationInfoSecurity>Unchanged</ImpersonationInfoSecurity>
  </DataSourceImpersonationInfo>
</Database>
"@
$rutaDb = Join-Path $dirProy 'SC360_SSIS.database'
if (-not (Test-Path -LiteralPath $rutaDb)) { Set-Content -LiteralPath $rutaDb -Value $database -Encoding utf8BOM }
$rutaParams = Join-Path $dirProy 'Project.params'
if (-not (Test-Path -LiteralPath $rutaParams)) { Set-Content -LiteralPath $rutaParams -Value "<?xml version=`"1.0`"?>`r`n<SSIS:Parameters xmlns:SSIS=`"www.microsoft.com/SqlServer/SSIS`" />" -Encoding utf8BOM }

$sln = Join-Path $dirSsis 'SC360_SSIS.sln'
if (-not (Test-Path -LiteralPath $sln)) {
    $g = [guid]::NewGuid().ToString().ToUpper()
    $solucion = @"
Microsoft Visual Studio Solution File, Format Version 12.00
# Visual Studio Version 18
VisualStudioVersion = 18.0.0.0
MinimumVisualStudioVersion = 10.0.40219.1
Project("{C9674DCB-5085-4A16-B785-4C70DD1589BD}") = "SC360_SSIS", "SC360_SSIS\SC360_SSIS.dtproj", "{$g}"
EndProject
Global
GlobalSection(SolutionConfigurationPlatforms) = preSolution
Development|Default = Development|Default
EndGlobalSection
GlobalSection(ProjectConfigurationPlatforms) = postSolution
{$g}.Development|Default.ActiveCfg = Development
{$g}.Development|Default.Build.0 = Development
EndGlobalSection
GlobalSection(SolutionProperties) = preSolution
HideSolutionNode = FALSE
EndGlobalSection
EndGlobal
"@
    Set-Content -LiteralPath $sln -Value $solucion -Encoding utf8BOM
}
$gk = Join-Path $dirSsis '.gitkeep'; if (Test-Path $gk) { Remove-Item $gk }
Write-Output "PROYECTO_OK|$sln|$dtproj|paquete $idPaquete"
