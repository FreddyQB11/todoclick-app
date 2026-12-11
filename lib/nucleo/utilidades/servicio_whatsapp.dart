import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

class ServicioWhatsapp {
  /// Número oficial de soporte / ventas de TodoClick (Bolivia +591)
  static const String telefonoTienda = '59173032125';

  /// Limpia caracteres no numéricos y antepone 591 si es un celular boliviano de 8 dígitos
  static String _formatearNumeroBolivia(String telefonoRaw) {
    String soloDigitos = telefonoRaw.replaceAll(RegExp(r'[^0-9]'), '');
    if (soloDigitos.isEmpty) return '';
    if (soloDigitos.length == 8 &&
        (soloDigitos.startsWith('6') || soloDigitos.startsWith('7'))) {
      return '591$soloDigitos';
    }
    return soloDigitos;
  }

  /// Abre WhatsApp (App móvil o WhatsApp Web) con un mensaje prellenado
  static Future<void> abrirChat({
    required BuildContext context,
    required String telefonoDestino,
    required String mensaje,
  }) async {
    final numeroLimpio = _formatearNumeroBolivia(telefonoDestino);
    if (numeroLimpio.isEmpty) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('El usuario no tiene un número de teléfono válido.'),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    final uri = Uri.parse(
      'https://wa.me/$numeroLimpio?text=${Uri.encodeComponent(mensaje)}',
    );

    final lanzado = await launchUrl(
      uri,
      mode: LaunchMode.externalApplication,
    );

    if (!lanzado && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No se pudo abrir WhatsApp en este dispositivo.'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  /// Formatea la lista de detalle_pedidos incluyendo Marca, Talla, Color y Precio
  static String formatearResumenProductos(List<dynamic>? detalles) {
    if (detalles == null || detalles.isEmpty) return '';
    final lineas = <String>[];
    for (final item in detalles) {
      if (item is! Map) continue;
      final int cant = (item['cantidad'] as num?)?.toInt() ?? 1;
      final double pUnit =
          (item['precio_unitario'] as num?)?.toDouble() ?? 0.0;
      final double subtotal = cant * pUnit;

      final varProd = item['variantes_producto'];
      final prodMap = varProd?['productos'];
      final String nom = prodMap?['nombre']?.toString() ?? 'Producto';
      final String marca =
          prodMap?['marcas']?['nombre']?.toString().trim() ?? '';
      final String talla = varProd?['talla']?.toString().trim() ?? '';
      final String color = varProd?['color']?.toString().trim() ?? '';

      final extras = <String>[];
      if (marca.isNotEmpty) extras.add('Marca: $marca');
      if (talla.isNotEmpty) extras.add('Talla: $talla');
      if (color.isNotEmpty) extras.add('Color: $color');

      final etiqueta =
          extras.isEmpty ? nom : '$nom (${extras.join(' | ')})';
      final textoPrecio = pUnit > 0
          ? ' — Bs. ${pUnit.toStringAsFixed(2)} c/u (Subtotal: Bs. ${subtotal.toStringAsFixed(2)})'
          : '';
      lineas.add('• ${cant}x $etiqueta$textoPrecio');
    }
    return lineas.isEmpty
        ? ''
        : '\n\n*Detalle del pedido:*\n${lineas.join('\n')}';
  }

  /// Mensaje del Cliente hacia la tienda TodoClick desde "Mis Pedidos"
  static Future<void> consultarPedidoCliente({
    required BuildContext context,
    required int ordenId,
    required double total,
    required String estadoNombre,
    required String nombreCliente,
    List<dynamic>? detalles,
  }) async {
    final bloqueDetalle = formatearResumenProductos(detalles);
    final mensaje = 'Hola *TodoClick*, soy *$nombreCliente*. '
        'Te escribo respecto a mi *Orden #${ordenId.toString().padLeft(5, '0')}* '
        'por un total de *Bs. ${total.toStringAsFixed(2)}* '
        '(Estado actual: _${estadoNombre}_).'
        '$bloqueDetalle\n\n'
        'Quisiera consultar / adjuntar mi comprobante.';

    await abrirChat(
      context: context,
      telefonoDestino: telefonoTienda,
      mensaje: mensaje,
    );
  }

  /// Mensaje del Administrador hacia el Cliente desde "Gestión de Pedidos"
  static Future<void> notificarEstadoAlCliente({
    required BuildContext context,
    required String telefonoCliente,
    required String nombreCliente,
    required int ordenId,
    required double total,
    required String estadoNombre,
    List<dynamic>? detalles,
  }) async {
    final bloqueDetalle = formatearResumenProductos(detalles);
    final mensaje = 'Hola *$nombreCliente*, te saludamos de *TodoClick*. '
        'Te informamos que tu *Orden #${ordenId.toString().padLeft(5, '0')}* '
        '(Total: *Bs. ${total.toStringAsFixed(2)}*) '
        'ahora se encuentra en estado: *${estadoNombre.toUpperCase()}*.'
        '$bloqueDetalle\n\n'
        '¡Gracias por tu preferencia!';

    await abrirChat(
      context: context,
      telefonoDestino: telefonoCliente,
      mensaje: mensaje,
    );
  }
}