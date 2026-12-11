import 'dart:typed_data';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../nucleo/configuracion/configuracion_supabase.dart';
import '../../carrito/modelos/item_carrito.dart';

typedef FilaPedidoDB = Map<String, dynamic>;

class ServicioPedidos {
  final SupabaseClient _supabase = ConfiguracionSupabase.cliente;

  /// Obtiene las direcciones de entrega activas del usuario actual
  Future<List<FilaPedidoDB>> obtenerMisDirecciones() async {
    final usuario = _supabase.auth.currentUser;
    if (usuario == null) return [];

    final datos = await _supabase
        .from('direcciones')
        .select('id, ciudad, zona_barrio, calle_numero, referencia, es_principal')
        .eq('perfil_id', usuario.id)
        .eq('activa', true)
        .order('es_principal', ascending: false)
        .order('id', ascending: false);

    return List<FilaPedidoDB>.from(datos);
  }

  /// Registra una nueva dirección de entrega para el cliente y la marca como principal
  Future<int> crearDireccion({
    required String ciudad,
    required String zonaBarrio,
    required String calleNumero,
    String? referencia,
  }) async {
    final usuario = _supabase.auth.currentUser;
    if (usuario == null) throw Exception('Sesión no iniciada.');

    // Desmarcar anteriores para que no queden duplicadas como Principal
    await _supabase
        .from('direcciones')
        .update({'es_principal': false}).eq('perfil_id', usuario.id);

    final res = await _supabase
        .from('direcciones')
        .insert({
          'perfil_id': usuario.id,
          'ciudad': ciudad.trim(),
          'zona_barrio': zonaBarrio.trim(),
          'calle_numero': calleNumero.trim(),
          'referencia': referencia?.trim() ?? '',
          'es_principal': true,
          'activa': true,
        })
        .select('id')
        .single();

    return (res['id'] as num).toInt();
  }

  /// Procesa la compra completa: sube comprobante si es QR y llama al RPC procesar_compra
  Future<int> confirmarPedido({
    required int direccionId,
    required int metodoPagoId, // 1 = QR, 2 = Contra Entrega
    required List<ItemCarrito> items,
    XFile? comprobanteQr,
  }) async {
    final usuario = _supabase.auth.currentUser;
    if (usuario == null) throw Exception('Debes iniciar sesión para comprar.');

    String? rutaComprobante;

    if (metodoPagoId == 1) {
      if (comprobanteQr == null) {
        throw Exception('Debes adjuntar la captura o foto del comprobante QR.');
      }
      final Uint8List bytes = await comprobanteQr.readAsBytes();
      final String extension = comprobanteQr.name.split('.').last.toLowerCase();
      rutaComprobante =
          '${usuario.id}/pago_${DateTime.now().millisecondsSinceEpoch}.$extension';

      await _supabase.storage.from('comprobantes-pago').uploadBinary(
            rutaComprobante,
            bytes,
            fileOptions: FileOptions(
              contentType: extension == 'pdf'
                  ? 'application/pdf'
                  : 'image/${extension == 'jpg' ? 'jpeg' : extension}',
              upsert: false,
            ),
          );
    }

    final pedidoId = await _supabase.rpc(
      'procesar_compra',
      params: {
        'p_perfil_id': usuario.id,
        'p_direccion_id': direccionId,
        'p_metodo_pago_id': metodoPagoId,
        'p_comprobante_url': rutaComprobante,
        'p_items': items.map((e) => e.toJsonRpc()).toList(),
      },
    );

    return (pedidoId as num).toInt();
  }

  /// Obtiene los pedidos del cliente autenticado con todos los datos para seguimiento y PDF
  Future<List<FilaPedidoDB>> obtenerMisPedidos() async {
    final usuario = _supabase.auth.currentUser;
    if (usuario == null) return [];

    final datos = await _supabase
        .from('pedidos')
        .select('''
          id,
          total,
          creado_en,
          estado_id,
          estados_pedido(id, nombre),
          perfiles(primer_nombre, apellido_paterno, telefono),
          direcciones(ciudad, zona_barrio, calle_numero, referencia),
          detalle_pedidos(
            cantidad,
            precio_unitario,
            variantes_producto(talla, color, productos(nombre, marcas(nombre)))
          ),
          pagos(metodo_pago_id, comprobante_url, metodos_pago(nombre))
        ''')
        .eq('perfil_id', usuario.id)
        .order('id', ascending: false);

    return List<FilaPedidoDB>.from(datos);
  }

  /// Obtiene TODOS los pedidos para el panel del Administrador
  Future<List<FilaPedidoDB>> listarTodosLosPedidosAdmin() async {
    final datos = await _supabase
        .from('pedidos')
        .select('''
          id,
          total,
          creado_en,
          estado_id,
          estados_pedido(id, nombre),
          perfiles(primer_nombre, apellido_paterno, telefono),
          direcciones(ciudad, zona_barrio, calle_numero, referencia),
          detalle_pedidos(
            cantidad,
            precio_unitario,
            variantes_producto(talla, color, productos(nombre, marcas(nombre)))
          ),
          pagos(id, metodo_pago_id, comprobante_url, metodos_pago(nombre))
        ''')
        .order('id', ascending: false);

    return List<FilaPedidoDB>.from(datos);
  }

  /// Obtiene el catálogo de estados de pedido
  Future<List<FilaPedidoDB>> obtenerEstadosPedido() async {
    final datos = await _supabase
        .from('estados_pedido')
        .select('id, nombre')
        .order('id');
    return List<FilaPedidoDB>.from(datos);
  }

  /// Actualiza el estado del pedido desde el panel Administrador
  Future<void> actualizarEstadoPedido({
    required int pedidoId,
    required int nuevoEstadoId,
  }) async {
    await _supabase
        .from('pedidos')
        .update({'estado_id': nuevoEstadoId})
        .eq('id', pedidoId);
  }

  /// Genera una URL firmada temporal (10 min) para ver el comprobante QR privado
  Future<String> obtenerUrlComprobantePrivado(String rutaStorage) async {
    return await _supabase.storage
        .from('comprobantes-pago')
        .createSignedUrl(rutaStorage, 600);
  }
}