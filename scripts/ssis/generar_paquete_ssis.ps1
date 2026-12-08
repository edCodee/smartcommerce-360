<#
  SmartCommerce 360 - Genera el paquete SSIS SC360_Carga_DW.dtsx con el modelo de objetos oficial de SSIS
  (SQL Server 2025, ensamblados 17.0.0.0). Requiere Windows PowerShell 5.1 (ensamblados .NET Framework).
  La construcción se hace en C# (compilado en memoria con Add-Type), igual que en la documentación de Microsoft,
  porque PowerShell no puede convertir los objetos COM del flujo de datos a sus interfaces.
  Las columnas del flujo de datos se leen de las bases reales (ReinitializeMetaData) y el paquete se valida
  con el motor de SSIS antes de guardarlo. Lo invoca scripts/09_ssis.ps1 -Generar.
#>
param(
    [Parameter(Mandatory = $true)][string]$Salida,
    [Parameter(Mandatory = $true)][string]$Servidor,
    [Parameter(Mandatory = $true)][string]$BaseOperacional,
    [Parameter(Mandatory = $true)][string]$BaseDw,
    [Parameter(Mandatory = $true)][string]$ArchivoConsulta
)
$ErrorActionPreference = 'Stop'
$firma = 'Version=17.0.0.0, Culture=neutral, PublicKeyToken=89845dcd8080cc91'
$referencias = foreach ($a in 'Microsoft.SqlServer.ManagedDTS', 'Microsoft.SqlServer.DTSPipelineWrap', 'Microsoft.SqlServer.DTSRuntimeWrap') {
    ([System.Reflection.Assembly]::Load("$a, $firma")).Location
}
$consulta = ((Get-Content -LiteralPath $ArchivoConsulta -Encoding UTF8) | Where-Object { $_.Trim() -and $_ -notmatch '^\s*--' }) -join "`r`n"

$codigo = @"
using System;
using System.Collections.Generic;
using Microsoft.SqlServer.Dts.Runtime;
using Microsoft.SqlServer.Dts.Pipeline.Wrapper;

public static class Sc360GeneradorSsis
{
    public static string Generar(string salida, string servidor, string baseOp, string baseDw, string consulta)
    {
        Application app = new Application();
        Package pkg = new Package();
        pkg.Name = "SC360_Carga_DW";
        pkg.Description = "SmartCommerce 360: extrae ventas de SQL Server operacional, integra Odoo, SQL Server y CSV, y carga el Data Warehouse de forma incremental.";
        pkg.ProtectionLevel = DTSProtectionLevel.DontSaveSensitive;

        ConnectionManager cmOp = NuevaConexion(pkg, "CM_Operacional", servidor, baseOp);
        ConnectionManager cmDw = NuevaConexion(pkg, "CM_DW", servidor, baseDw);

        TaskHost t1 = NuevaTareaSql(pkg.Executables, "Iniciar ejecución", "Abre la ejecución en ctl.Ejecucion_ETL (INICIAL o INCREMENTAL) y vacía el aterrizaje", cmDw, "EXEC etl.usp_iniciar_ejecucion @proceso = 'SC360_Carga_DW'");
        TaskHost t2 = (TaskHost)pkg.Executables.Add("STOCK:PipelineTask");
        t2.Name = "Extraer ventas SQL Server";
        t2.Description = "Flujo de datos: origen OLE DB (fuente operacional) hacia etl.ventas_sqlserver (DW)";
        TaskHost t3 = NuevaTareaSql(pkg.Executables, "Cargar dimensiones", "Dim_Cliente, Dim_Producto y Dim_Sucursal desde Odoo (staging): MERGE por clave de negocio, SCD tipo 1", cmDw, "EXEC etl.usp_cargar_dimensiones");
        TaskHost t4 = NuevaTareaSql(pkg.Executables, "Cargar Fact_Ventas", "Integra Odoo, SQL Server y CSV; homologa, valida relaciones y carga incremental por sistema_origen + id_detalle", cmDw, "EXEC etl.usp_cargar_ventas");
        TaskHost t5 = NuevaTareaSql(pkg.Executables, "Cargar tendencias e inventario", "Fact_Tendencias (producto-fecha) y Fact_Inventario (producto-sucursal)", cmDw, "EXEC etl.usp_cargar_tendencias_inventario");
        TaskHost t6 = NuevaTareaSql(pkg.Executables, "Finalizar ejecución", "Marca la ejecución como EXITOSA con el resumen de la carga", cmDw, "EXEC etl.usp_finalizar_ejecucion");

        // Flujo de datos: OLE DB Source -> OLE DB Destination (fast load)
        MainPipe mp = (MainPipe)t2.InnerObject;

        IDTSComponentMetaData100 src = mp.ComponentMetaDataCollection.New();
        src.ComponentClassID = ClaseComponente(app, "OLEDBSource");
        CManagedComponentWrapper srcI = src.Instantiate();
        srcI.ProvideComponentProperties();
        src.Name = "Origen operacional";
        src.Description = "Detalle de ventas con su cabecera (LEFT JOIN) desde la fuente operacional";
        src.RuntimeConnectionCollection[0].ConnectionManagerID = cmOp.ID;
        src.RuntimeConnectionCollection[0].ConnectionManager = DtsConvert.GetExtendedInterface(cmOp);
        srcI.SetComponentProperty("AccessMode", 2);
        srcI.SetComponentProperty("SqlCommand", consulta);
        srcI.AcquireConnections(null);
        srcI.ReinitializeMetaData();
        srcI.ReleaseConnections();

        IDTSComponentMetaData100 dst = mp.ComponentMetaDataCollection.New();
        dst.ComponentClassID = ClaseComponente(app, "OLEDBDestination");
        CManagedComponentWrapper dstI = dst.Instantiate();
        dstI.ProvideComponentProperties();
        dst.Name = "Aterrizaje DW";
        dst.Description = "Carga rápida en etl.ventas_sqlserver; la homologación y validación las hace etl.usp_cargar_ventas";
        dst.RuntimeConnectionCollection[0].ConnectionManagerID = cmDw.ID;
        dst.RuntimeConnectionCollection[0].ConnectionManager = DtsConvert.GetExtendedInterface(cmDw);
        dstI.SetComponentProperty("AccessMode", 3);
        dstI.SetComponentProperty("OpenRowset", "[etl].[ventas_sqlserver]");
        dstI.SetComponentProperty("FastLoadOptions", "TABLOCK,CHECK_CONSTRAINTS");

        IDTSPath100 ruta = mp.PathCollection.New();
        ruta.AttachPathAndPropagateNotifications(src.OutputCollection[0], dst.InputCollection[0]);
        dstI.AcquireConnections(null);
        dstI.ReinitializeMetaData();
        dstI.ReleaseConnections();

        IDTSInput100 entrada = dst.InputCollection[0];
        IDTSVirtualInput100 virtualIn = entrada.GetVirtualInput();
        int mapeadas = 0;
        foreach (IDTSVirtualInputColumn100 vc in virtualIn.VirtualInputColumnCollection)
        {
            IDTSExternalMetadataColumn100 externa = null;
            foreach (IDTSExternalMetadataColumn100 e in entrada.ExternalMetadataColumnCollection)
            {
                if (string.Equals(e.Name, vc.Name, StringComparison.OrdinalIgnoreCase)) { externa = e; }
            }
            if (externa != null)
            {
                IDTSInputColumn100 col = dstI.SetUsageType(entrada.ID, virtualIn, vc.LineageID, DTSUsageType.UT_READONLY);
                dstI.MapInputColumn(entrada.ID, col.ID, externa.ID);
                mapeadas++;
            }
        }
        if (mapeadas != 10) { throw new Exception("Se mapearon " + mapeadas + " columnas en el destino (se esperaban 10)"); }

        // Orden de ejecución
        Executable[] orden = new Executable[] { t1, t2, t3, t4, t5, t6 };
        for (int i = 0; i < orden.Length - 1; i++) { pkg.PrecedenceConstraints.Add(orden[i], orden[i + 1]); }

        // Manejador de errores: marca la ejecución como FALLIDA
        DtsEventHandler eh = (DtsEventHandler)pkg.EventHandlers.Add("OnError");
        NuevaTareaSql(eh.Executables, "Registrar ejecución fallida", "Marca la ejecución abierta como FALLIDA en ctl.Ejecucion_ETL", cmDw,
            "EXEC etl.usp_finalizar_ejecucion @estado = 'FALLIDA', @mensaje = N'Error en el paquete SSIS: revisar el registro de ejecución'");

        // Validación con el motor de SSIS y guardado
        DTSExecResult r = pkg.Validate(pkg.Connections, pkg.Variables, null, null);
        if (r != DTSExecResult.Success)
        {
            List<string> errores = new List<string>();
            foreach (DtsError e in pkg.Errors) { errores.Add(e.Description); }
            throw new Exception("Validación fallida: " + string.Join(" | ", errores.ToArray()));
        }
        app.SaveToXml(salida, pkg, null);
        return "PAQUETE_OK|" + salida + "|columnas mapeadas: " + mapeadas + "|validación: " + r.ToString();
    }

    static ConnectionManager NuevaConexion(Package pkg, string nombre, string servidor, string db)
    {
        ConnectionManager cm = pkg.Connections.Add("OLEDB");
        cm.Name = nombre;
        cm.Description = "OLE DB Driver 19 for SQL Server, autenticación de Windows, base " + db;
        cm.ConnectionString = "Data Source=" + servidor + ";Initial Catalog=" + db + ";Provider=MSOLEDBSQL19;Integrated Security=SSPI;Use Encryption for Data=Optional;Trust Server Certificate=True;Application Name=SC360_SSIS;Auto Translate=False;";
        return cm;
    }

    static TaskHost NuevaTareaSql(Executables contenedor, string nombre, string descripcion, ConnectionManager cm, string sql)
    {
        TaskHost t = (TaskHost)contenedor.Add("STOCK:SQLTask");
        t.Name = nombre;
        t.Description = descripcion;
        t.Properties["Connection"].SetValue(t, cm.ID);
        t.Properties["SqlStatementSource"].SetValue(t, sql);
        return t;
    }

    static string ClaseComponente(Application app, string patron)
    {
        foreach (PipelineComponentInfo info in app.PipelineComponentInfos)
        {
            if (info.CreationName.IndexOf(patron, StringComparison.OrdinalIgnoreCase) >= 0) { return info.CreationName; }
        }
        throw new Exception("No se encontró el componente " + patron + " en SSIS");
    }
}
"@
Add-Type -TypeDefinition $codigo -ReferencedAssemblies $referencias -Language CSharp
Write-Output ([Sc360GeneradorSsis]::Generar($Salida, $Servidor, $BaseOperacional, $BaseDw, $consulta))
