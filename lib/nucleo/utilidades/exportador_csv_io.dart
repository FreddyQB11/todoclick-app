import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

Future<void> guardarYDescargarCsv(
  BuildContext context,
  String contenidoCsv,
  String nombreArchivo,
) async {
  try {
    Directory? carpetaDestino;

    if (Platform.isWindows) {
      final userProfile = Platform.environment['USERPROFILE'];
      if (userProfile != null) {
        final dirDescargas = Directory('$userProfile\\Downloads');
        if (await dirDescargas.exists()) {
          carpetaDestino = dirDescargas;
        }
      }
    } else if (Platform.isAndroid) {
      final dirAndroid = Directory('/storage/emulated/0/Download');
      if (await dirAndroid.exists()) {
        carpetaDestino = dirAndroid;
      }
    }

    carpetaDestino ??= Directory.systemTemp;

    final archivo = File('${carpetaDestino.path}/$nombreArchivo');
    await archivo.writeAsBytes(utf8.encode(contenidoCsv), flush: true);

    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Reporte listo: $nombreArchivo'),
        backgroundColor: Colors.green.shade700,
        duration: const Duration(seconds: 6),
        action: SnackBarAction(
          label: 'Abrir / Excel',
          textColor: Colors.white,
          onPressed: () async {
            await Share.shareXFiles(
              [XFile(archivo.path, mimeType: 'text/csv')],
              subject: nombreArchivo,
            );
          },
        ),
      ),
    );
  } catch (e) {
    await Clipboard.setData(ClipboardData(text: contenidoCsv));
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Reporte copiado al portapapeles ($e).'),
        backgroundColor: Colors.orange,
      ),
    );
  }
}