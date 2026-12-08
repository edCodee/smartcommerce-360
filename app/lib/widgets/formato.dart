/// Formato de números, montos, porcentajes y fechas (sin dependencias externas).
String formatoNumero(num valor, {int decimales = 0}) {
  final negativo = valor < 0;
  final partes = valor.abs().toStringAsFixed(decimales).split('.');
  final parteEntera = partes[0];
  final buffer = StringBuffer();
  for (var i = 0; i < parteEntera.length; i++) {
    if (i > 0 && (parteEntera.length - i) % 3 == 0) buffer.write(',');
    buffer.write(parteEntera[i]);
  }
  final texto = decimales > 0 ? '${buffer.toString()}.${partes[1]}' : buffer.toString();
  return negativo ? '-$texto' : texto;
}

String moneda(num valor) => valor < 0 ? '-\$${formatoNumero(-valor, decimales: 2)}' : '\$${formatoNumero(valor, decimales: 2)}';

String entero(num valor) => formatoNumero(valor);

String decimal(num valor, int decimales) => formatoNumero(valor, decimales: decimales);

String porcentaje(num valor) => '${formatoNumero(valor, decimales: 2)} %';

String compacto(num valor) {
  final v = valor.abs();
  if (v >= 1000000) return '${(valor / 1000000).toStringAsFixed(2)} M';
  if (v >= 1000) return '${(valor / 1000).toStringAsFixed(1)} K';
  return valor.toStringAsFixed(0);
}

String fechaCorta(DateTime f) => '${f.day.toString().padLeft(2, '0')}/${f.month.toString().padLeft(2, '0')}/${f.year}';
