import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sc360_app/modelos/modelos.dart';
import 'package:sc360_app/widgets/formato.dart';

/// Respuestas reales de la API guardadas en la Fase 9 (evidencias/fase9/respuestas).
Map<String, dynamic> _leer(String nombre) => jsonDecode(File('test/fixtures/$nombre.json').readAsStringSync()) as Map<String, dynamic>;

List<Map<String, dynamic>> _datos(String nombre) => (_leer(nombre)['datos'] as List).cast<Map<String, dynamic>>();

void main() {
  group('Modelos construidos desde respuestas reales de la API', () {
    test('indicadores', () {
      final i = Indicadores.desdeJson(_leer('indicadores')['datos'] as Map<String, dynamic>);
      expect(i.cantidadVentas, greaterThan(0));
      expect(i.ingresosNetos, greaterThan(0));
      expect(i.vacio, isFalse);
    });

    test('indicadores mensuales', () {
      final meses = _datos('indicadores_mensual').map(IndicadorMensual.desdeJson).toList();
      expect(meses, isNotEmpty);
      expect(meses.first.mes, isNotEmpty);
    });

    test('ranking de productos', () {
      final ranking = _datos('productos_ranking').map(ProductoRanking.desdeJson).toList();
      expect(ranking.first.posicion, 1);
      expect(ranking.first.ingresosNetos, greaterThanOrEqualTo(ranking.last.ingresosNetos));
    });

    test('sucursales', () {
      final sucursales = _datos('sucursales').map(SucursalRendimiento.desdeJson).toList();
      expect(sucursales, isNotEmpty);
      expect(sucursales.fold<double>(0, (a, s) => a + s.participacionPct), closeTo(100, 0.5));
    });

    test('clústeres', () {
      final r = ResumenClusters.desdeJson(_leer('clusters'));
      expect(r.clusters.length, r.modelo.k);
      expect(r.clusters.every((c) => c.segmento.isNotEmpty), isTrue);
    });

    test('segmentación paginada', () {
      final p = PaginaClientes.desdeJson(_leer('segmentacion'));
      expect(p.total, greaterThan(0));
      expect(p.clientes.length, lessThanOrEqualTo(p.tamano));
    });

    test('catálogos', () {
      final c = Catalogos.desdeJson(_leer('catalogos')['datos'] as Map<String, dynamic>);
      expect(c.sucursales, isNotEmpty);
      expect(c.categorias, isNotEmpty);
      expect(c.fechaDesde, isNotNull);
    });
  });

  group('Formato', () {
    test('moneda', () => expect(moneda(1234567.891), '\$1,234,567.89'));
    test('entero', () => expect(entero(58679), '58,679'));
    test('porcentaje', () => expect(porcentaje(51.25), '51.25 %'));
    test('negativos', () => expect(moneda(-1500), '-\$1,500.00'));
  });
}
