import 'dart:typed_data';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../nucleo/configuracion/configuracion_supabase.dart';

typedef FilaDB = Map<String, dynamic>;

class ServicioAdminProductos {
  final SupabaseClient _supabase = ConfiguracionSupabase.cliente;

  // =========================================================================
  // CRUD DE CATEGORÍAS
  // =========================================================================

  Future<List<FilaDB>> obtenerCategorias() async {
    final datos = await _supabase
        .from('categorias')
        .select('id, nombre, descripcion')
        .order('id');
    return List<FilaDB>.from(datos);
  }

  Future<void> crearCategoria({
    required String nombre,
    String? descripcion,
  }) async {
    await _supabase.from('categorias').insert({
      'nombre': nombre.trim(),
      'descripcion': descripcion?.trim() ?? '',
    });
  }

  Future<void> actualizarCategoria({
    required int id,
    required String nombre,
    String? descripcion,
  }) async {
    await _supabase.from('categorias').update({
      'nombre': nombre.trim(),
      'descripcion': descripcion?.trim() ?? '',
    }).eq('id', id);
  }

  Future<void> eliminarCategoria(int id) async {
    await _supabase.from('categorias').delete().eq('id', id);
  }

  // =========================================================================
  // CRUD DE MARCAS
  // =========================================================================

  Future<List<FilaDB>> obtenerMarcas() async {
    final datos = await _supabase
        .from('marcas')
        .select('id, nombre')
        .order('id');
    return List<FilaDB>.from(datos);
  }

  Future<int> crearMarca(String nombreMarca) async {
    final res = await _supabase
        .from('marcas')
        .insert({'nombre': nombreMarca.trim()})
        .select('id')
        .single();
    return (res['id'] as num).toInt();
  }

  Future<void> actualizarMarca({
    required int id,
    required String nombre,
  }) async {
    await _supabase
        .from('marcas')
        .update({'nombre': nombre.trim()}).eq('id', id);
  }

  Future<void> eliminarMarca(int id) async {
    await _supabase.from('marcas').delete().eq('id', id);
  }

  // =========================================================================
  // CRUD DE PRODUCTOS Y GESTIÓN DE GALERÍA DE FOTOS
  // =========================================================================

  Future<List<FilaDB>> listarProductosConDetalle() async {
    final datos = await _supabase
        .from('productos')
        .select('''
          id,
          nombre,
          descripcion,
          precio_base,
          activo,
          categorias(id, nombre),
          marcas(id, nombre),
          imagenes_producto(id, url_imagen, es_principal, orden),
          variantes_producto(id, talla, color, precio_extra, stock)
        ''')
        .order('id', ascending: false);

    return List<FilaDB>.from(datos);
  }

  Future<void> registrarProductoCompleto({
    required int categoriaId,
    required int marcaId,
    required String nombre,
    required String descripcion,
    required double precioBase,
    required List<FilaDB> variantes,
    required List<XFile> imagenes,
  }) async {
    if (imagenes.length < 4) {
      throw Exception(
          'Debes seleccionar al menos 4 fotografías para el producto.');
    }
    if (variantes.isEmpty) {
      throw Exception('Debes agregar al menos una variante o stock inicial.');
    }

    final productoCreado = await _supabase
        .from('productos')
        .insert({
          'categoria_id': categoriaId,
          'marca_id': marcaId,
          'nombre': nombre.trim(),
          'descripcion': descripcion.trim(),
          'precio_base': precioBase,
          'activo': true,
        })
        .select('id')
        .single();

    final int productoId = (productoCreado['id'] as num).toInt();

    final filasVariantes = variantes.map((v) {
      final String? talla = (v['talla'] as String?)?.trim();
      final String? color = (v['color'] as String?)?.trim();
      return {
        'producto_id': productoId,
        'talla': (talla == null || talla.isEmpty) ? null : talla,
        'color': (color == null || color.isEmpty) ? null : color,
        'precio_extra': v['precio_extra'] ?? 0.0,
        'stock': v['stock'] ?? 0,
        'activo': true,
      };
    }).toList();

    await _supabase.from('variantes_producto').insert(filasVariantes);

    await agregarFotosAProducto(
      productoId: productoId,
      nuevasImagenes: imagenes,
      ordenInicial: 1,
      marcarPrimeraComoPortada: true,
    );
  }

  /// Sube una o varias fotos nuevas a un producto existente
  Future<void> agregarFotosAProducto({
    required int productoId,
    required List<XFile> nuevasImagenes,
    int ordenInicial = 1,
    bool marcarPrimeraComoPortada = false,
  }) async {
    for (int i = 0; i < nuevasImagenes.length; i++) {
      final XFile archivo = nuevasImagenes[i];
      final Uint8List bytes = await archivo.readAsBytes();
      final String extension = archivo.name.split('.').last.toLowerCase();
      final String nombreArchivo =
          'prod_${productoId}_${DateTime.now().millisecondsSinceEpoch}_${i + 1}.$extension';

      await _supabase.storage.from('fotos-productos').uploadBinary(
            nombreArchivo,
            bytes,
            fileOptions: FileOptions(
              contentType: 'image/${extension == 'jpg' ? 'jpeg' : extension}',
              upsert: false,
            ),
          );

      final String urlPublica = _supabase.storage
          .from('fotos-productos')
          .getPublicUrl(nombreArchivo);

      await _supabase.from('imagenes_producto').insert({
        'producto_id': productoId,
        'url_imagen': urlPublica,
        'es_principal': marcarPrimeraComoPortada && i == 0,
        'orden': ordenInicial + i,
      });
    }
  }

  /// Establece una fotografía específica como la portada principal del producto
  Future<void> establecerFotoPrincipal({
    required int productoId,
    required int imagenId,
  }) async {
    await _supabase
        .from('imagenes_producto')
        .update({'es_principal': false}).eq('producto_id', productoId);

    await _supabase
        .from('imagenes_producto')
        .update({'es_principal': true}).eq('id', imagenId);
  }

  /// Elimina una fotografía individual (de Storage y de imagenes_producto)
  Future<void> eliminarFotoIndividual(FilaDB imagen) async {
    final int imagenId = (imagen['id'] as num).toInt();
    final String url = imagen['url_imagen']?.toString() ?? '';

    final segmento = url.split('/fotos-productos/');
    if (segmento.length == 2 && segmento[1].isNotEmpty) {
      await _supabase.storage.from('fotos-productos').remove([segmento[1]]);
    }

    await _supabase.from('imagenes_producto').delete().eq('id', imagenId);
  }

  /// Actualiza datos generales del producto y el stock de sus variantes
  Future<void> actualizarProductoYStock({
    required int productoId,
    required String nombre,
    required String descripcion,
    required double precioBase,
    required bool activo,
    required List<FilaDB> variantesActualizadas,
  }) async {
    await _supabase.from('productos').update({
      'nombre': nombre.trim(),
      'descripcion': descripcion.trim(),
      'precio_base': precioBase,
      'activo': activo,
    }).eq('id', productoId);

    for (final v in variantesActualizadas) {
      await _supabase.from('variantes_producto').update({
        'stock': (v['stock'] as num).toInt(),
        'precio_extra': (v['precio_extra'] as num?)?.toDouble() ?? 0.0,
      }).eq('id', v['id']);
    }
  }

  /// Actualización rápida (+ / -) del stock de una variante individual desde la tarjeta
  Future<void> actualizarStockRapidoVariante({
    required int varianteId,
    required int nuevoStock,
  }) async {
    final int stockValidado = nuevoStock < 0 ? 0 : nuevoStock;
    await _supabase
        .from('variantes_producto')
        .update({'stock': stockValidado}).eq('id', varianteId);
  }

  Future<void> cambiarEstadoProducto(int productoId, bool activo) async {
    await _supabase
        .from('productos')
        .update({'activo': activo}).eq('id', productoId);
  }

  Future<String> eliminarProductoSeguro(FilaDB producto) async {
    final int productoId = (producto['id'] as num).toInt();
    final vars = List<FilaDB>.from(producto['variantes_producto'] ?? []);
    final idsVariantes = vars.map((v) => v['id']).toList();

    bool tieneVentas = false;
    if (idsVariantes.isNotEmpty) {
      final detalles = await _supabase
          .from('detalle_pedidos')
          .select('id')
          .inFilter('variante_id', idsVariantes)
          .limit(1);
      tieneVentas = (detalles as List).isNotEmpty;
    }

    if (tieneVentas) {
      await cambiarEstadoProducto(productoId, false);
      return 'El producto tiene pedidos históricos. Se desactivó para ocultarlo de la tienda sin perder el historial.';
    }

    final imgs = List<FilaDB>.from(producto['imagenes_producto'] ?? []);
    final List<String> rutasStorage = [];
    for (final img in imgs) {
      final url = img['url_imagen']?.toString() ?? '';
      final segmento = url.split('/fotos-productos/');
      if (segmento.length == 2 && segmento[1].isNotEmpty) {
        rutasStorage.add(segmento[1]);
      }
    }
    if (rutasStorage.isNotEmpty) {
      await _supabase.storage.from('fotos-productos').remove(rutasStorage);
    }

    await _supabase
        .from('imagenes_producto')
        .delete()
        .eq('producto_id', productoId);
    await _supabase
        .from('variantes_producto')
        .delete()
        .eq('producto_id', productoId);
    await _supabase.from('productos').delete().eq('id', productoId);

    return 'Producto eliminado definitivamente.';
  }
}