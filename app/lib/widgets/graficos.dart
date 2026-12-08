import 'package:flutter/material.dart';

import 'formato.dart';

const List<Color> _coloresCluster = [Color(0xFFE76F51), Color(0xFF2A9D8F), Color(0xFF264653), Color(0xFFE9C46A), Color(0xFF8E44AD)];

Color colorCluster(int cluster) => _coloresCluster[(cluster - 1).abs() % _coloresCluster.length];

/// Tarjeta de indicador.
class TarjetaIndicador extends StatelessWidget {
  const TarjetaIndicador({super.key, required this.titulo, required this.valor, required this.icono, required this.color});

  final String titulo;
  final String valor;
  final IconData icono;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final texto = Theme.of(context).textTheme;
    return SizedBox(
      width: 230,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [Icon(icono, color: color), const SizedBox(width: 8), Expanded(child: Text(titulo, style: texto.labelLarge))]),
            const SizedBox(height: 10),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(valor, style: texto.headlineSmall?.copyWith(fontWeight: FontWeight.bold)),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Dato con etiqueta (para métricas secundarias).
class DatoEtiquetado extends StatelessWidget {
  const DatoEtiquetado(this.etiqueta, this.valor, {super.key});

  final String etiqueta;
  final String valor;

  @override
  Widget build(BuildContext context) {
    final texto = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(color: Theme.of(context).colorScheme.surfaceContainerHighest, borderRadius: BorderRadius.circular(8)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        Text(etiqueta, style: texto.labelSmall),
        Text(valor, style: texto.titleSmall),
      ]),
    );
  }
}

/// Barra horizontal proporcional al máximo de la serie.
class BarraHorizontal extends StatelessWidget {
  const BarraHorizontal({super.key, required this.etiqueta, required this.valor, required this.maximo, required this.texto, this.color, this.subtitulo});

  final String etiqueta;
  final double valor;
  final double maximo;
  final String texto;
  final Color? color;
  final String? subtitulo;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final colorBarra = color ?? tema.colorScheme.primary;
    final proporcion = maximo <= 0 ? 0.0 : (valor / maximo).clamp(0.0, 1.0).toDouble();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text(etiqueta, style: tema.textTheme.titleSmall, overflow: TextOverflow.ellipsis)),
          const SizedBox(width: 8),
          Text(texto, style: tema.textTheme.labelLarge),
        ]),
        if (subtitulo != null) Text(subtitulo!, style: tema.textTheme.bodySmall),
        const SizedBox(height: 4),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(value: proporcion, minHeight: 10, color: colorBarra, backgroundColor: colorBarra.withValues(alpha: 0.15)),
        ),
      ]),
    );
  }
}

class SerieGrafico {
  const SerieGrafico(this.nombre, this.valores, this.color);

  final String nombre;
  final List<double> valores;
  final Color color;
}

/// Gráfico de líneas simple dibujado con CustomPainter.
class GraficoLineas extends StatelessWidget {
  const GraficoLineas({super.key, required this.series, required this.etiquetas, this.alto = 240});

  final List<SerieGrafico> series;
  final List<String> etiquetas;
  final double alto;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final maximo = series.expand((s) => s.valores).fold<double>(0, (a, b) => b > a ? b : a);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('Máximo: ${compacto(maximo)}', style: tema.textTheme.bodySmall),
      const SizedBox(height: 4),
      SizedBox(
        height: alto,
        width: double.infinity,
        child: CustomPaint(painter: _PintorLineas(series, maximo, tema.colorScheme.outlineVariant)),
      ),
      const SizedBox(height: 6),
      Row(children: [
        for (final e in etiquetas)
          Expanded(child: Text(e, textAlign: TextAlign.center, overflow: TextOverflow.ellipsis, style: tema.textTheme.labelSmall)),
      ]),
      const SizedBox(height: 8),
      Wrap(spacing: 16, children: [
        for (final s in series)
          Row(mainAxisSize: MainAxisSize.min, children: [
            Container(width: 12, height: 12, color: s.color),
            const SizedBox(width: 6),
            Text(s.nombre, style: tema.textTheme.bodySmall),
          ]),
      ]),
    ]);
  }
}

class _PintorLineas extends CustomPainter {
  _PintorLineas(this.series, this.maximo, this.colorGuia);

  final List<SerieGrafico> series;
  final double maximo;
  final Color colorGuia;

  @override
  void paint(Canvas canvas, Size size) {
    final guia = Paint()
      ..color = colorGuia
      ..strokeWidth = 1;
    for (var i = 0; i <= 4; i++) {
      final y = size.height * i / 4;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), guia);
    }
    if (maximo <= 0) return;
    for (final s in series) {
      final n = s.valores.length;
      if (n == 0) continue;
      final lapiz = Paint()
        ..color = s.color
        ..strokeWidth = 2.5
        ..style = PaintingStyle.stroke;
      final punto = Paint()..color = s.color;
      final camino = Path();
      for (var i = 0; i < n; i++) {
        final x = size.width * (i + 0.5) / n;
        final y = size.height - (s.valores[i] / maximo) * (size.height - 8) - 4;
        if (i == 0) {
          camino.moveTo(x, y);
        } else {
          camino.lineTo(x, y);
        }
        canvas.drawCircle(Offset(x, y), 3.5, punto);
      }
      canvas.drawPath(camino, lapiz);
    }
  }

  @override
  bool shouldRepaint(covariant _PintorLineas anterior) => anterior.series != series || anterior.maximo != maximo;
}
