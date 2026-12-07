SMARTCOMMERCE 360 V4 - Odoo 16
1. Copiar smartcommerce360 a custom_addons, reiniciar Odoo, actualizar lista de aplicaciones e instalar (o actualizar si ya existe V3).
2. Entrar como administrador a SmartCommerce 360 > Generador de datos.
3. Presionar Autogenerar datos. En una base nueva se crean 13.014 registros.
4. Descargar los CSV y el script SQL correspondiente o el ZIP completo. Los archivos del asistente son temporales y pueden regenerarse.
5. Ejecutar SOLO un script SQL en una base externa nueva: SQL Server (supletorio original) o PostgreSQL (alternativa). Nunca en la base interna de Odoo.
6. Consumir las API autenticadas /smartcommerce/api/clientes, productos, categorias, sucursales, inventario, ventas, detalles. Paginación offset y limit (máximo 2000). Autenticación de sesión Odoo.
Semilla fija 3602026; conserva los resultados V3. Si detecta registros modificados o adicionales, detiene la operación sin borrarlos. Se recomienda base de laboratorio nueva.
