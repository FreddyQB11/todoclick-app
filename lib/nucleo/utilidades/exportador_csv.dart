import 'package:flutter/material.dart';
import 'exportador_csv_stub.dart'
    if (dart.library.html) 'exportador_csv_web.dart'
    if (dart.library.io) 'exportador_csv_io.dart';

Future<void> exportarCsvMultiplataforma(
  BuildContext context,
  String contenidoCsv,
  String nombreArchivo,
) async {
  // Agregamos BOM UTF-8 (\uFEFF) para que Excel reconozca tildes y ñ automáticamente
  final csvConBom = '\uFEFF$contenidoCsv';
  await guardarYDescargarCsv(context, csvConBom, nombreArchivo);
}