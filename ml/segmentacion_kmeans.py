"""
SmartCommerce 360 - Fase 8: segmentación de clientes con K-Means.

1. Extrae del Data Warehouse un registro por cliente con compras válidas: identificador, nombre,
   edad, gasto total y frecuencia de compra (ventas distintas por sistema de origen + id de venta,
   no líneas de detalle).
2. Estandariza edad, gasto total y frecuencia (z-score) y entrena K-Means con 3 clústeres y semilla fija.
3. Evalúa k = 2..8 (inercia y Silhouette) como referencia, calcula el Silhouette del modelo final,
   perfila los clústeres, genera gráficos y guarda la segmentación en el DW (esquema ml) para la API.

Uso: ml/.venv/Scripts/python.exe ml/segmentacion_kmeans.py   (lo invoca scripts/12_kmeans.ps1)
La conexión usa autenticación de Windows y los datos de .env; el código no contiene credenciales.
"""
import json
import warnings
from pathlib import Path

import matplotlib

matplotlib.use("Agg")
import matplotlib.pyplot as plt  # noqa: E402
import numpy as np  # noqa: E402
import pandas as pd  # noqa: E402
import pyodbc  # noqa: E402
from sklearn.cluster import KMeans  # noqa: E402
from sklearn.metrics import silhouette_score  # noqa: E402
from sklearn.preprocessing import StandardScaler  # noqa: E402

warnings.filterwarnings("ignore")

RAIZ = Path(__file__).resolve().parents[1]
RESULTADOS = RAIZ / "ml" / "resultados"
SEMILLA = 3602026
K = 3
VARIABLES = ["edad", "gasto_total", "frecuencia"]
NOMBRES_VARIABLES = {"edad": "Edad", "gasto_total": "Gasto total", "frecuencia": "Frecuencia (ventas)"}
RECOMENDACIONES = {
    "Alto valor": "Fidelización y retención: beneficios exclusivos, preventas y atención preferente para proteger su gasto.",
    "Valor medio": "Crecimiento: venta cruzada y paquetes por categoría para elevar el ticket y la frecuencia de compra.",
    "Bajo valor": "Activación: promociones de entrada, cupones por segunda compra y campañas de reactivación de bajo costo.",
}

CONSULTA_CLIENTES = """
SELECT c.sk_cliente, c.id_cliente, c.nombre, c.edad, c.ciudad,
       COUNT(DISTINCT CONCAT(v.sistema_origen, '|', v.id_venta_origen)) AS frecuencia,
       CAST(SUM(v.total_neto) AS float) AS gasto_total,
       SUM(v.cantidad) AS unidades
FROM dw.Fact_Ventas v
JOIN dw.Dim_Cliente c ON c.sk_cliente = v.sk_cliente
WHERE c.sk_cliente > 0
GROUP BY c.sk_cliente, c.id_cliente, c.nombre, c.edad, c.ciudad
ORDER BY c.id_cliente
"""
CONSULTA_CATEGORIAS = """
SELECT v.sk_cliente, p.nombre_categoria AS categoria, CAST(SUM(v.total_neto) AS float) AS ingresos
FROM dw.Fact_Ventas v
JOIN dw.Dim_Producto p ON p.sk_producto = v.sk_producto
WHERE v.sk_cliente > 0
GROUP BY v.sk_cliente, p.nombre_categoria
"""


def leer_env(ruta: Path) -> dict:
    cfg = {}
    for linea in ruta.read_text(encoding="utf-8").splitlines():
        linea = linea.strip()
        if not linea or linea.startswith("#") or "=" not in linea:
            continue
        clave, valor = linea.split("=", 1)
        cfg[clave.strip()] = valor.strip()
    return cfg


def conectar(cfg: dict) -> pyodbc.Connection:
    driver = cfg.get("SQL_DRIVER", "ODBC Driver 18 for SQL Server")
    servidor = cfg.get("SQL_SERVER", "localhost")
    base = cfg.get("SQL_DB_DW", "SC360_DW")
    return pyodbc.connect(f"Driver={{{driver}}};Server={servidor};Database={base};Trusted_Connection=yes;TrustServerCertificate=yes;")


def consultar(cn: pyodbc.Connection, sql: str) -> pd.DataFrame:
    cur = cn.cursor()
    cur.execute(sql)
    columnas = [d[0] for d in cur.description]
    return pd.DataFrame.from_records([tuple(f) for f in cur.fetchall()], columns=columnas)


def nivel_valor(z_gasto: float) -> str:
    if z_gasto > 0.5:
        return "Alto valor"
    if z_gasto < -0.5:
        return "Bajo valor"
    return "Valor medio"


def sufijo_edad(z_edad: float) -> str:
    if z_edad > 0.5:
        return " - mayores"
    if z_edad < -0.5:
        return " - jóvenes"
    return ""


def graficos(df: pd.DataFrame, centros: dict, nombres: dict, evaluacion: list, perfiles: list) -> list:
    RESULTADOS.mkdir(parents=True, exist_ok=True)
    archivos = []
    colores = plt.cm.tab10.colors
    for x, y, archivo, titulo in [
        ("frecuencia", "gasto_total", "kmeans_frecuencia_gasto.png", "Clústeres: frecuencia de compra vs. gasto total"),
        ("edad", "gasto_total", "kmeans_edad_gasto.png", "Clústeres: edad vs. gasto total"),
    ]:
        fig, ax = plt.subplots(figsize=(10, 6))
        for c in sorted(nombres):
            s = df[df["cluster"] == c]
            ax.scatter(s[x], s[y], s=22, alpha=0.65, color=colores[c - 1], label=f"Clúster {c}: {nombres[c]} ({len(s)})")
            ax.scatter(centros[c][VARIABLES.index(x)], centros[c][VARIABLES.index(y)], marker="X", s=320,
                       color=colores[c - 1], edgecolor="black", linewidth=1.5)
        ax.set_xlabel(NOMBRES_VARIABLES[x])
        ax.set_ylabel(NOMBRES_VARIABLES[y])
        ax.set_title(titulo + " (X = centro)")
        ax.yaxis.set_major_formatter(matplotlib.ticker.FuncFormatter(lambda v, _: f"${v:,.0f}"))
        ax.grid(alpha=0.3)
        ax.legend(loc="best", fontsize=9)
        fig.tight_layout()
        fig.savefig(RESULTADOS / archivo, dpi=120)
        plt.close(fig)
        archivos.append(archivo)

    fig, ejes = plt.subplots(1, 3, figsize=(14, 4.8))
    etiquetas = [f"{p['cluster']}" for p in perfiles]
    for ax, campo, titulo in zip(ejes, ["gasto_promedio", "frecuencia_promedio", "edad_promedio"],
                                 ["Gasto promedio ($)", "Frecuencia promedio (ventas)", "Edad promedio (años)"]):
        valores = [p[campo] for p in perfiles]
        barras = ax.bar(etiquetas, valores, color=[colores[p["cluster"] - 1] for p in perfiles])
        ax.bar_label(barras, labels=[f"{v:,.1f}" for v in valores], fontsize=9)
        ax.set_title(titulo)
        ax.set_xlabel("Clúster")
        ax.grid(axis="y", alpha=0.3)
    fig.suptitle("Perfil promedio por clúster")
    fig.tight_layout()
    fig.savefig(RESULTADOS / "kmeans_perfiles.png", dpi=120)
    plt.close(fig)
    archivos.append("kmeans_perfiles.png")

    fig, ax1 = plt.subplots(figsize=(9, 5))
    ks = [e["k"] for e in evaluacion]
    ax1.plot(ks, [e["inercia"] for e in evaluacion], marker="o", color="tab:blue", label="Inercia")
    ax1.set_xlabel("Número de clústeres (k)")
    ax1.set_ylabel("Inercia", color="tab:blue")
    ax2 = ax1.twinx()
    ax2.plot(ks, [e["silhouette"] for e in evaluacion], marker="s", color="tab:orange", label="Silhouette")
    ax2.set_ylabel("Silhouette", color="tab:orange")
    ax1.axvline(K, color="gray", linestyle="--")
    ax1.set_title(f"Evaluación de k (modelo final: k = {K})")
    ax1.grid(alpha=0.3)
    fig.tight_layout()
    fig.savefig(RESULTADOS / "kmeans_evaluacion_k.png", dpi=120)
    plt.close(fig)
    archivos.append("kmeans_evaluacion_k.png")
    return archivos


def guardar_dw(cn, df, perfiles, silhouette, inercia) -> int:
    cur = cn.cursor()
    try:
        cur.execute("UPDATE ml.Modelo_Ejecucion SET vigente = 0 WHERE vigente = 1")
        cur.execute(
            "INSERT INTO ml.Modelo_Ejecucion (algoritmo, k, semilla, variables, estandarizacion, n_clientes, silhouette, inercia, vigente) "
            "OUTPUT INSERTED.id_modelo VALUES (?, ?, ?, ?, ?, ?, ?, ?, 1)",
            "KMeans", K, SEMILLA, ", ".join(VARIABLES), "StandardScaler (z-score)", int(len(df)), round(silhouette, 6), round(inercia, 6),
        )
        id_modelo = int(cur.fetchone()[0])
        cur.fast_executemany = True
        cur.executemany(
            "INSERT INTO ml.Resumen_Cluster (id_modelo, cluster, segmento, clientes, porcentaje_clientes, gasto_promedio, frecuencia_promedio, "
            "edad_promedio, ticket_promedio, porcentaje_ingresos, categoria_principal, centro_edad, centro_gasto, centro_frecuencia, "
            "centro_z_edad, centro_z_gasto, centro_z_frecuencia, interpretacion, recomendacion) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)",
            [(id_modelo, p["cluster"], p["segmento"], p["clientes"], p["porcentaje_clientes"], p["gasto_promedio"], p["frecuencia_promedio"],
              p["edad_promedio"], p["ticket_promedio"], p["porcentaje_ingresos"], p["categoria_principal"], p["centro_edad"], p["centro_gasto"],
              p["centro_frecuencia"], p["centro_z_edad"], p["centro_z_gasto"], p["centro_z_frecuencia"], p["interpretacion"], p["recomendacion"])
             for p in perfiles],
        )
        cur.executemany(
            "INSERT INTO ml.Segmentacion_Cliente (id_modelo, sk_cliente, id_cliente, cliente, edad, ciudad, gasto_total, frecuencia, "
            "ticket_promedio, cluster, segmento, distancia_centro) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)",
            [(id_modelo, int(r.sk_cliente), str(r.id_cliente), str(r.nombre), int(r.edad), str(r.ciudad), round(float(r.gasto_total), 2),
              int(r.frecuencia), round(float(r.ticket_promedio), 2), int(r.cluster), str(r.segmento), round(float(r.distancia_centro), 6))
             for r in df.itertuples()],
        )
        cn.commit()
    except Exception:
        cn.rollback()
        raise
    return id_modelo


def main() -> None:
    cfg = leer_env(RAIZ / ".env")
    cn = conectar(cfg)
    df = consultar(cn, CONSULTA_CLIENTES)
    if df.empty:
        raise SystemExit("El DW no tiene ventas: ejecutar primero la carga con SSIS")
    df["edad"] = pd.to_numeric(df["edad"])
    df["gasto_total"] = pd.to_numeric(df["gasto_total"])
    df["frecuencia"] = pd.to_numeric(df["frecuencia"]).astype(int)
    df = df.dropna(subset=VARIABLES).reset_index(drop=True)
    df["ticket_promedio"] = df["gasto_total"] / df["frecuencia"]

    X = df[VARIABLES].to_numpy(dtype=float)
    escalador = StandardScaler().fit(X)
    Xz = escalador.transform(X)

    evaluacion = []
    for k in range(2, 9):
        m = KMeans(n_clusters=k, random_state=SEMILLA, n_init=10).fit(Xz)
        evaluacion.append({"k": k, "inercia": round(float(m.inertia_), 4), "silhouette": round(float(silhouette_score(Xz, m.labels_)), 4)})

    modelo = KMeans(n_clusters=K, random_state=SEMILLA, n_init=10).fit(Xz)
    etiquetas = modelo.labels_
    silhouette = float(silhouette_score(Xz, etiquetas))
    medias = pd.Series(df["gasto_total"].to_numpy()).groupby(etiquetas).mean().sort_values()
    mapa = {int(original): i + 1 for i, original in enumerate(medias.index)}
    df["cluster"] = [mapa[int(e)] for e in etiquetas]
    df["distancia_centro"] = modelo.transform(Xz)[np.arange(len(Xz)), etiquetas]
    centros_z = {mapa[o]: modelo.cluster_centers_[o] for o in range(K)}
    centros = {c: escalador.inverse_transform(z.reshape(1, -1))[0] for c, z in centros_z.items()}

    categorias = consultar(cn, CONSULTA_CATEGORIAS).merge(df[["sk_cliente", "cluster"]], on="sk_cliente")
    categoria_cluster = (categorias.groupby(["cluster", "categoria"])["ingresos"].sum().reset_index()
                         .sort_values(["cluster", "ingresos"], ascending=[True, False]).groupby("cluster").first()["categoria"])

    total_ingresos = float(df["gasto_total"].sum())
    nombres, niveles = {}, {}
    for c in sorted(centros):
        niveles[c] = nivel_valor(centros_z[c][1])
        nombres[c] = niveles[c] + sufijo_edad(centros_z[c][0])
    vistos = {}
    for c in sorted(nombres):
        vistos[nombres[c]] = vistos.get(nombres[c], 0) + 1
    for c in sorted(nombres):
        if vistos[nombres[c]] > 1:
            nombres[c] = f"{nombres[c]} (grupo {c})"
    df["segmento"] = df["cluster"].map(nombres)

    perfiles = []
    for c in sorted(centros):
        s = df[df["cluster"] == c]
        p = {
            "cluster": c, "segmento": nombres[c], "clientes": int(len(s)),
            "porcentaje_clientes": round(100.0 * len(s) / len(df), 2),
            "gasto_promedio": round(float(s["gasto_total"].mean()), 2),
            "frecuencia_promedio": round(float(s["frecuencia"].mean()), 2),
            "edad_promedio": round(float(s["edad"].mean()), 2),
            "ticket_promedio": round(float(s["gasto_total"].sum() / s["frecuencia"].sum()), 2),
            "porcentaje_ingresos": round(100.0 * float(s["gasto_total"].sum()) / total_ingresos, 2),
            "categoria_principal": str(categoria_cluster.get(c, "")),
            "centro_edad": round(float(centros[c][0]), 4), "centro_gasto": round(float(centros[c][1]), 4),
            "centro_frecuencia": round(float(centros[c][2]), 4),
            "centro_z_edad": round(float(centros_z[c][0]), 6), "centro_z_gasto": round(float(centros_z[c][1]), 6),
            "centro_z_frecuencia": round(float(centros_z[c][2]), 6),
        }
        p["interpretacion"] = (
            f"{p['clientes']} clientes ({p['porcentaje_clientes']:.1f} %) con gasto promedio de ${p['gasto_promedio']:,.2f}, "
            f"{p['frecuencia_promedio']:.1f} compras en promedio, ticket de ${p['ticket_promedio']:,.2f} y {p['edad_promedio']:.1f} años "
            f"de edad promedio; generan el {p['porcentaje_ingresos']:.1f} % de los ingresos. Categoría principal: {p['categoria_principal']}."
        )
        recomendacion = RECOMENDACIONES[niveles[c]]
        if "jóvenes" in nombres[c]:
            recomendacion += " Priorizar canales digitales y mensajes orientados a un público joven."
        elif "mayores" in nombres[c]:
            recomendacion += " Priorizar atención personalizada y canales tradicionales."
        p["recomendacion"] = recomendacion
        perfiles.append(p)

    archivos = graficos(df, centros, nombres, evaluacion, perfiles)
    RESULTADOS.mkdir(parents=True, exist_ok=True)
    df[["id_cliente", "nombre", "edad", "ciudad", "gasto_total", "frecuencia", "ticket_promedio", "cluster", "segmento", "distancia_centro"]] \
        .round({"gasto_total": 2, "ticket_promedio": 2, "distancia_centro": 6}) \
        .to_csv(RESULTADOS / "segmentacion_clientes.csv", index=False, encoding="utf-8-sig")
    pd.DataFrame(perfiles).to_csv(RESULTADOS / "resumen_clusters.csv", index=False, encoding="utf-8-sig")
    pd.DataFrame(evaluacion).to_csv(RESULTADOS / "evaluacion_k.csv", index=False, encoding="utf-8-sig")

    id_modelo = guardar_dw(cn, df, perfiles, silhouette, float(modelo.inertia_))
    resumen = {
        "id_modelo": id_modelo, "n_clientes": int(len(df)), "k": K, "semilla": SEMILLA, "variables": VARIABLES,
        "silhouette": round(silhouette, 6), "inercia": round(float(modelo.inertia_), 4),
        "media_variables": [round(float(v), 4) for v in escalador.mean_],
        "desviacion_variables": [round(float(v), 4) for v in escalador.scale_],
        "evaluacion": evaluacion, "clusters": perfiles, "graficos": archivos,
    }
    (RESULTADOS / "resultado.json").write_text(json.dumps(resumen, ensure_ascii=False, indent=2), encoding="utf-8")
    print("RESULTADO_JSON|" + json.dumps(resumen))


if __name__ == "__main__":
    main()
