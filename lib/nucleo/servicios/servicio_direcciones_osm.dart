import 'dart:convert';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:http/http.dart' as http;

class SugerenciaDireccionBolivia {
  final String etiquetaCompleta;
  final String ciudad;
  final String zonaBarrio;
  final String calleAvenida;

  const SugerenciaDireccionBolivia({
    required this.etiquetaCompleta,
    required this.ciudad,
    required this.zonaBarrio,
    required this.calleAvenida,
  });
}

class ServicioDireccionesOsm {
  Future<List<SugerenciaDireccionBolivia>> buscarDireccionesBolivia(
    String consulta, {
    String? ciudadPreferida,
  }) async {
    final texto = consulta.trim();
    if (texto.length < 3) return [];

    // 1. Intentar búsqueda acotada a la ciudad elegida (si aplica)
    if (ciudadPreferida != null &&
        ciudadPreferida.isNotEmpty &&
        !texto.toLowerCase().contains(ciudadPreferida.toLowerCase())) {
      final conCiudad = await _consultarNominatim('$texto, $ciudadPreferida');
      if (conCiudad.isNotEmpty) return conCiudad;
    }

    // 2. Respaldo: buscar en toda Bolivia
    return _consultarNominatim(texto);
  }

  Future<List<SugerenciaDireccionBolivia>> _consultarNominatim(
      String query) async {
    final uri = Uri.https(
      'nominatim.openstreetmap.org',
      '/search',
      {
        'q': query,
        'format': 'jsonv2',
        'addressdetails': '1',
        'countrycodes': 'bo',
        'limit': '6',
        'accept-language': 'es',
        'email': 'soporte@todoclick.bo',
      },
    );

    // En Web (Chrome) NO se debe enviar User-Agent porque el navegador bloquea la petición
    final Map<String, String> headers = kIsWeb
        ? {'Accept': 'application/json'}
        : {
            'Accept': 'application/json',
            'User-Agent': 'TodoClickBoliviaApp/1.0 (soporte@todoclick.bo)',
          };

    final respuesta = await http
        .get(uri, headers: headers)
        .timeout(const Duration(seconds: 8));

    if (respuesta.statusCode != 200) {
      throw Exception('Servidor de mapas respondió HTTP ${respuesta.statusCode}');
    }

    final List<dynamic> datos = jsonDecode(respuesta.body) as List<dynamic>;

    return datos.map((item) {
      final map = item as Map<String, dynamic>;
      final address = (map['address'] as Map<String, dynamic>?) ?? {};

      final String ciudadCruda = (address['city'] ??
              address['town'] ??
              address['village'] ??
              address['municipality'] ??
              address['county'] ??
              address['state'] ??
              'El Alto')
          .toString();

      final String ciudad = _normalizarCiudadBolivia(ciudadCruda);

      final String zona = (address['suburb'] ??
              address['neighbourhood'] ??
              address['quarter'] ??
              address['city_district'] ??
              address['residential'] ??
              '')
          .toString();

      final String via = (address['road'] ??
              address['pedestrian'] ??
              address['square'] ??
              address['amenity'] ??
              address['commercial'] ??
              map['name'] ??
              '')
          .toString();
      final String numero = (address['house_number'] ?? '').toString();
      final String calleCompleta =
          numero.isNotEmpty && via.isNotEmpty ? '$via #$numero' : via;

      return SugerenciaDireccionBolivia(
        etiquetaCompleta: map['display_name']?.toString() ?? query,
        ciudad: ciudad,
        zonaBarrio: zona,
        calleAvenida: calleCompleta,
      );
    }).toList();
  }

  String _normalizarCiudadBolivia(String raw) {
    final lower = raw.toLowerCase();
    if (lower.contains('alto')) return 'El Alto';
    if (lower.contains('paz')) return 'La Paz';
    if (lower.contains('cochabamba')) return 'Cochabamba';
    if (lower.contains('santa cruz')) return 'Santa Cruz';
    if (lower.contains('oruro')) return 'Oruro';
    if (lower.contains('potos')) return 'Potosí';
    if (lower.contains('sucre')) return 'Sucre';
    if (lower.contains('tarija')) return 'Tarija';
    if (lower.contains('trinidad')) return 'Trinidad';
    if (lower.contains('cobija')) return 'Cobija';
    return 'El Alto';
  }
}