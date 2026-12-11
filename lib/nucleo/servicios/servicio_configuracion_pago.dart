import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../configuracion/configuracion_supabase.dart';

typedef FilaConfigPago = Map<String, dynamic>;

class ServicioConfiguracionPago {
  final _cliente = ConfiguracionSupabase.cliente;

  /// Obtiene la configuración bancaria y URL del QR (con respaldo seguro)
  Future<FilaConfigPago> obtenerConfiguracionPago() async {
    final res = await _cliente
        .from('configuracion_pagos')
        .select('*')
        .eq('id', 1)
        .maybeSingle();

    if (res != null) {
      return FilaConfigPago.from(res);
    }

    return {
      'id': 1,
      'banco': 'Banco Nacional de Bolivia',
      'titular': 'Freddy Eulogio Quispe Beltran',
      'numero_cuenta': '1503211498',
      'qr_url': null,
    };
  }

  /// Sube (opcionalmente) una nueva imagen de QR y guarda los datos bancarios
  Future<void> guardarConfiguracionPago({
    required String banco,
    required String titular,
    required String numeroCuenta,
    XFile? nuevaImagenQr,
    String? qrUrlActual,
  }) async {
    String? urlFinal = qrUrlActual;

    if (nuevaImagenQr != null) {
      final bytes = await nuevaImagenQr.readAsBytes();
      final marcaTiempo = DateTime.now().millisecondsSinceEpoch;
      final rutaArchivo = 'qr_bnb_$marcaTiempo.png';

      await _cliente.storage.from('qr_tienda').uploadBinary(
            rutaArchivo,
            bytes,
            fileOptions: const FileOptions(
              contentType: 'image/png',
              upsert: true,
            ),
          );

      urlFinal =
          _cliente.storage.from('qr_tienda').getPublicUrl(rutaArchivo);
    }

    await _cliente.from('configuracion_pagos').upsert({
      'id': 1,
      'banco': banco.trim(),
      'titular': titular.trim(),
      'numero_cuenta': numeroCuenta.trim(),
      'qr_url': urlFinal,
      'actualizado_en': DateTime.now().toIso8601String(),
    });
  }
}