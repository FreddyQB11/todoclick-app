// ignore: avoid_web_libraries_in_flutter
import 'dart:html' as html;
import 'dart:convert';
import 'package:flutter/material.dart';

Future<void> guardarYDescargarCsv(
  BuildContext context,
  String contenidoCsv,
  String nombreArchivo,
) async {
  final bytes = utf8.encode(contenidoCsv);
  final blob = html.Blob([bytes], 'text/csv;charset=utf-8;');
  final url = html.Url.createObjectUrlFromBlob(blob);

  final anchor = html.AnchorElement(href: url)
    ..setAttribute('download', nombreArchivo)
    ..style.display = 'none';

  html.document.body?.children.add(anchor);
  anchor.click();
  anchor.remove();
  html.Url.revokeObjectUrl(url);

  if (!context.mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text('Archivo "$nombreArchivo" descargado en tu carpeta Descargas.'),
      backgroundColor: Colors.green,
    ),
  );
}