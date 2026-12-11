import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';
import '../../../nucleo/servicios/servicio_configuracion_pago.dart';
import '../../autenticacion/servicios/servicio_autenticacion.dart';
import '../servicios/servicio_admin_productos.dart';
import 'pantalla_dashboard_admin.dart';
import 'pantalla_nuevo_producto.dart';
import 'pantalla_pedidos_admin.dart';
import 'pantalla_usuarios_admin.dart';

enum FiltroStockCatalogoAdmin {
  activos,
  stockBajo,
  pausados,
}

class PantallaPanelAdmin extends StatefulWidget {
  const PantallaPanelAdmin({super.key});

  @override
  State<PantallaPanelAdmin> createState() => _PantallaPanelAdminState();
}

class _PantallaPanelAdminState extends State<PantallaPanelAdmin>
    with SingleTickerProviderStateMixin {
  final _servicio = ServicioAdminProductos();
  final _servicioConfigPago = ServicioConfiguracionPago();
  final _servicioAuth = ServicioAutenticacion();
  final _buscadorCtrl = TextEditingController();
  final _selectorImagen = ImagePicker();
  final ValueNotifier<int> _syncMetricasNotifier = ValueNotifier<int>(0);

  static const Color _azulKlein = Color(0xFF0033AA);
  static const Color _naranjaPapaya = Color(0xFFFF7711);
  static const int _umbralStockBajo = 3; // Stock <= 3 (coincide con Métricas)

  int _seccionAdmin = 0; // 0: Catálogo, 1: Pedidos, 2: Métricas, 3: Usuarios
  late TabController _tabCatalogoController;

  List<FilaDB> _productos = [];
  List<FilaDB> _categorias = [];
  List<FilaDB> _marcas = [];
  final Set<int> _variantesActualizando = {};
  final Set<int> _productosCambiandoEstado = {};

  bool _cargando = true;
  String _textoBusqueda = '';
  String _nombreAdmin = '';
  FiltroStockCatalogoAdmin _filtroCatalogo = FiltroStockCatalogoAdmin.activos;

  @override
  void initState() {
    super.initState();
    _tabCatalogoController = TabController(length: 3, vsync: this);
    _tabCatalogoController.addListener(() => setState(() {}));
    _cargarTodo();
  }

  @override
  void dispose() {
    _tabCatalogoController.dispose();
    _buscadorCtrl.dispose();
    _syncMetricasNotifier.dispose();
    super.dispose();
  }

  void _notificarCambioAMetricas() {
    _syncMetricasNotifier.value++;
  }

  Future<void> _cargarTodo({bool silencioso = false}) async {
    if (!silencioso) {
      setState(() => _cargando = true);
    }
    try {
      String nombreCompleto = '';
      final perfil = await _servicioAuth.obtenerPerfilActual();
      if (perfil != null) {
        final pNombre = (perfil['primer_nombre'] ?? '').toString().trim();
        final aPaterno = (perfil['apellido_paterno'] ?? '').toString().trim();
        nombreCompleto = '$pNombre $aPaterno'.trim();
      }

      final prods = await _servicio.listarProductosConDetalle();
      final cats = await _servicio.obtenerCategorias();
      final mrcs = await _servicio.obtenerMarcas();
      if (!mounted) return;
      setState(() {
        _nombreAdmin = nombreCompleto;
        _productos = prods;
        _categorias = cats;
        _marcas = mrcs;
        _cargando = false;
      });
      _notificarCambioAMetricas();
    } catch (e) {
      if (!mounted) return;
      setState(() => _cargando = false);
      if (!silencioso) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error al cargar datos: $e')),
        );
      }
    }
  }

  bool _tieneAlertaStockBajo(FilaDB producto) {
    final vars = List<FilaDB>.from(producto['variantes_producto'] ?? []);
    if (vars.isEmpty) return true;
    return vars.any((v) => ((v['stock'] as num?)?.toInt() ?? 0) <= _umbralStockBajo);
  }

  bool _estaTotalmenteAgotado(FilaDB producto) {
    return _calcularStockTotal(producto) <= 0;
  }

  Future<void> _ajustarStockRapido({
    required FilaDB producto,
    required FilaDB variante,
    required int delta,
  }) async {
    final int varId = (variante['id'] as num).toInt();
    if (_variantesActualizando.contains(varId)) return;

    final int stockAnterior = (variante['stock'] as num?)?.toInt() ?? 0;
    final int nuevoStock = (stockAnterior + delta) < 0 ? 0 : (stockAnterior + delta);
    if (nuevoStock == stockAnterior) return;

    setState(() {
      _variantesActualizando.add(varId);
      variante['stock'] = nuevoStock;
    });

    try {
      await _servicio.actualizarStockRapidoVariante(
        varianteId: varId,
        nuevoStock: nuevoStock,
      );
      if (!mounted) return;
      setState(() {
        _variantesActualizando.remove(varId);
      });
      _notificarCambioAMetricas();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        variante['stock'] = stockAnterior;
        _variantesActualizando.remove(varId);
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('No se pudo actualizar el stock: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  Future<void> _alternarEstadoProductoRapido(FilaDB producto) async {
    final int productoId = (producto['id'] as num).toInt();
    if (_productosCambiandoEstado.contains(productoId)) return;

    final bool estadoAnterior = producto['activo'] == true;
    final bool nuevoEstado = !estadoAnterior;

    setState(() {
      _productosCambiandoEstado.add(productoId);
      producto['activo'] = nuevoEstado;
    });

    try {
      await _servicio.cambiarEstadoProducto(productoId, nuevoEstado);
      if (!mounted) return;
      setState(() {
        _productosCambiandoEstado.remove(productoId);
      });
      _notificarCambioAMetricas();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          duration: const Duration(seconds: 2),
          backgroundColor: nuevoEstado ? Colors.green.shade700 : Colors.grey.shade800,
          content: Text(
            nuevoEstado
                ? 'Producto reactivado y visible en la tienda'
                : 'Producto pausado (oculto para los clientes)',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        producto['activo'] = estadoAnterior;
        _productosCambiandoEstado.remove(productoId);
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error al cambiar estado: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  // =========================================================================
  // DIÁLOGO CONFIGURAR QR DE PAGO DE LA TIENDA
  // =========================================================================

  Future<void> _abrirDialogoConfigurarQr() async {
    final cfgActual = await _servicioConfigPago.obtenerConfiguracionPago();
    if (!mounted) return;

    final bancoCtrl = TextEditingController(
      text: cfgActual['banco']?.toString() ?? 'Banco Nacional de Bolivia',
    );
    final titularCtrl = TextEditingController(
      text: cfgActual['titular']?.toString() ??
          'Freddy Eulogio Quispe Beltran',
    );
    final cuentaCtrl = TextEditingController(
      text: cfgActual['numero_cuenta']?.toString() ?? '1503211498',
    );
    String? qrUrlExistente = cfgActual['qr_url']?.toString();
    XFile? nuevaImagenQr;
    Uint8List? bytesPreviewQr;
    bool guardando = false;

    final guardado = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Row(
            children: [
              Icon(Icons.qr_code_2, color: _azulKlein),
              SizedBox(width: 8),
              Expanded(child: Text('Configurar QR de Pago')),
            ],
          ),
          content: SizedBox(
            width: 440,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.grey.shade100,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.grey.shade300),
                    ),
                    child: Column(
                      children: [
                        if (bytesPreviewQr != null)
                          ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: Image.memory(bytesPreviewQr!,
                                height: 190, fit: BoxFit.contain),
                          )
                        else if (qrUrlExistente != null &&
                            qrUrlExistente.isNotEmpty)
                          ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: Image.network(qrUrlExistente,
                                height: 190, fit: BoxFit.contain),
                          )
                        else
                          const Padding(
                            padding: EdgeInsets.all(16),
                            child: Column(
                              children: [
                                Icon(Icons.qr_code_scanner,
                                    size: 72, color: Colors.grey),
                                SizedBox(height: 6),
                                Text(
                                  'Aún no has subido la imagen del QR bancario',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(color: Colors.grey),
                                ),
                              ],
                            ),
                          ),
                        const SizedBox(height: 10),
                        FilledButton.tonalIcon(
                          onPressed: guardando
                              ? null
                              : () async {
                                  final img = await _selectorImagen.pickImage(
                                    source: ImageSource.gallery,
                                    imageQuality: 90,
                                  );
                                  if (img == null) return;
                                  final bytes = await img.readAsBytes();
                                  setDialogState(() {
                                    nuevaImagenQr = img;
                                    bytesPreviewQr = bytes;
                                  });
                                },
                          icon: const Icon(Icons.upload_file),
                          label: Text(
                            (bytesPreviewQr != null ||
                                    (qrUrlExistente != null &&
                                        qrUrlExistente.isNotEmpty))
                                ? 'Cambiar imagen QR'
                                : 'Subir imagen QR (PNG/JPG)',
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: bancoCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Banco (visible en checkout) *',
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: titularCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Titular (visible en checkout) *',
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: cuentaCtrl,
                    decoration: const InputDecoration(
                      labelText: 'N° de Cuenta (registro interno admin)',
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: guardando ? null : () => Navigator.pop(ctx, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: guardando
                  ? null
                  : () async {
                      if (bancoCtrl.text.trim().isEmpty ||
                          titularCtrl.text.trim().isEmpty) {
                        return;
                      }
                      setDialogState(() => guardando = true);
                      try {
                        await _servicioConfigPago.guardarConfiguracionPago(
                          banco: bancoCtrl.text,
                          titular: titularCtrl.text,
                          numeroCuenta: cuentaCtrl.text,
                          nuevaImagenQr: nuevaImagenQr,
                          qrUrlActual: qrUrlExistente,
                        );
                        if (ctx.mounted) Navigator.pop(ctx, true);
                      } catch (e) {
                        setDialogState(() => guardando = false);
                        if (!mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text('Error al guardar QR: $e'),
                            backgroundColor: Colors.red,
                          ),
                        );
                      }
                    },
              child: guardando
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white),
                    )
                  : const Text('Guardar QR'),
            ),
          ],
        ),
      ),
    );

    if (guardado == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('QR y datos de pago actualizados en la tienda.'),
          backgroundColor: Colors.green,
        ),
      );
    }
  }

  String _obtenerPortada(FilaDB producto) {
    final imgs = List<FilaDB>.from(producto['imagenes_producto'] ?? []);
    if (imgs.isEmpty) return '';
    imgs.sort((a, b) => (a['orden'] ?? 99).compareTo(b['orden'] ?? 99));
    final principal = imgs.firstWhere(
      (img) => img['es_principal'] == true,
      orElse: () => imgs.first,
    );
    return principal['url_imagen']?.toString() ?? '';
  }

  int _calcularStockTotal(FilaDB producto) {
    final vars = List<FilaDB>.from(producto['variantes_producto'] ?? []);
    int total = 0;
    for (final v in vars) {
      total += (v['stock'] as num?)?.toInt() ?? 0;
    }
    return total;
  }

  // =========================================================================
  // DIÁLOGO EDITAR PRODUCTO + GESTOR DE GALERÍA DE FOTOS
  // =========================================================================

  Future<void> _abrirDialogoEditar(FilaDB producto) async {
    final int productoId = (producto['id'] as num).toInt();
    final nombreCtrl =
        TextEditingController(text: producto['nombre'].toString());
    final descCtrl =
        TextEditingController(text: (producto['descripcion'] ?? '').toString());
    final precioCtrl =
        TextEditingController(text: producto['precio_base'].toString());
    bool activo = producto['activo'] == true;
    bool guardando = false;
    bool procesandoFoto = false;

    List<FilaDB> fotosActuales =
        List<FilaDB>.from(producto['imagenes_producto'] ?? []);
    fotosActuales.sort((a, b) => (a['orden'] ?? 99).compareTo(b['orden'] ?? 99));

    final vars = List<FilaDB>.from(producto['variantes_producto'] ?? []);
    final stockCtrls = <int, TextEditingController>{};
    for (final v in vars) {
      stockCtrls[(v['id'] as num).toInt()] =
          TextEditingController(text: v['stock'].toString());
    }

    Future<void> refrescarFotosLocal(StateSetter setDialogState) async {
      final prodsActualizados = await _servicio.listarProductosConDetalle();
      final prodActual = prodsActualizados.firstWhere(
        (p) => (p['id'] as num).toInt() == productoId,
        orElse: () => producto,
      );
      final nuevas =
          List<FilaDB>.from(prodActual['imagenes_producto'] ?? []);
      nuevas.sort((a, b) => (a['orden'] ?? 99).compareTo(b['orden'] ?? 99));
      setDialogState(() {
        fotosActuales = nuevas;
        procesandoFoto = false;
      });
      await _cargarTodo(silencioso: true);
    }

    final actualizado = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(
            'Editar: ${producto['nombre']}',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          content: SizedBox(
            width: 560,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          'Galería de Fotos (${fotosActuales.length})',
                          style: const TextStyle(
                              fontWeight: FontWeight.bold, fontSize: 15),
                        ),
                      ),
                      FilledButton.tonalIcon(
                        onPressed: procesandoFoto
                            ? null
                            : () async {
                                final seleccionadas =
                                    await _selectorImagen.pickMultiImage(
                                  imageQuality: 85,
                                );
                                if (seleccionadas.isEmpty) return;
                                setDialogState(() => procesandoFoto = true);
                                try {
                                  await _servicio.agregarFotosAProducto(
                                    productoId: productoId,
                                    nuevasImagenes: seleccionadas,
                                    ordenInicial: fotosActuales.length + 1,
                                    marcarPrimeraComoPortada:
                                        fotosActuales.isEmpty,
                                  );
                                  await refrescarFotosLocal(setDialogState);
                                } catch (e) {
                                  setDialogState(() => procesandoFoto = false);
                                }
                              },
                        icon: const Icon(Icons.add_photo_alternate, size: 18),
                        label: const Text('Añadir'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (procesandoFoto) const LinearProgressIndicator(),
                  if (fotosActuales.isNotEmpty)
                    SizedBox(
                      height: 132,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: fotosActuales.length,
                        separatorBuilder: (_, __) => const SizedBox(width: 10),
                        itemBuilder: (_, idx) {
                          final img = fotosActuales[idx];
                          final bool esPortada = img['es_principal'] == true;
                          final int imgId = (img['id'] as num).toInt();

                          return Container(
                            width: 112,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: esPortada
                                    ? _azulKlein
                                    : Colors.grey.shade300,
                                width: esPortada ? 2.5 : 1,
                              ),
                            ),
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(6),
                                  child: Image.network(
                                    img['url_imagen'].toString(),
                                    fit: BoxFit.cover,
                                  ),
                                ),
                                Positioned(
                                  bottom: 4,
                                  left: 4,
                                  child: InkWell(
                                    onTap: esPortada || procesandoFoto
                                        ? null
                                        : () async {
                                            setDialogState(
                                                () => procesandoFoto = true);
                                            await _servicio
                                                .establecerFotoPrincipal(
                                              productoId: productoId,
                                              imagenId: imgId,
                                            );
                                            await refrescarFotosLocal(
                                                setDialogState);
                                          },
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 6, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: esPortada
                                            ? _azulKlein
                                            : Colors.black54,
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                      child: Text(
                                        esPortada ? 'PORTADA' : 'Usar portada',
                                        style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 10,
                                            fontWeight: FontWeight.bold),
                                      ),
                                    ),
                                  ),
                                ),
                                if (fotosActuales.length > 1)
                                  Positioned(
                                    top: 4,
                                    right: 4,
                                    child: InkWell(
                                      onTap: procesandoFoto
                                          ? null
                                          : () async {
                                              setDialogState(
                                                  () => procesandoFoto = true);
                                              await _servicio
                                                  .eliminarFotoIndividual(img);
                                              await refrescarFotosLocal(
                                                  setDialogState);
                                            },
                                      child: const CircleAvatar(
                                        radius: 12,
                                        backgroundColor: Colors.red,
                                        child: Icon(Icons.close,
                                            size: 14, color: Colors.white),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                  const Divider(height: 24),
                  TextField(
                    controller: nombreCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Nombre del producto *',
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: descCtrl,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      labelText: 'Descripción',
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: precioCtrl,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(
                      labelText: 'Precio base (Bs.) *',
                    ),
                  ),
                  const SizedBox(height: 8),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Producto visible en la tienda'),
                    subtitle: Text(activo
                        ? 'Publicado para los clientes'
                        : 'Pausado (oculto en el catálogo)'),
                    value: activo,
                    onChanged: (val) => setDialogState(() => activo = val),
                  ),
                  const Divider(height: 20),
                  const Text(
                    'Actualizar Stock por Variante:',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  ...vars.map((v) {
                    final int varId = (v['id'] as num).toInt();
                    final talla = v['talla']?.toString() ?? '';
                    final color = v['color']?.toString() ?? '';
                    final etiqueta = (talla.isEmpty && color.isEmpty)
                        ? 'Estándar'
                        : '$talla $color'.trim();
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Row(
                        children: [
                          Expanded(child: Text(etiqueta)),
                          SizedBox(
                            width: 110,
                            child: TextField(
                              controller: stockCtrls[varId],
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(
                                labelText: 'Stock',
                                isDense: true,
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  }),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: guardando ? null : () => Navigator.pop(ctx, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: guardando
                  ? null
                  : () async {
                      final double? precio =
                          double.tryParse(precioCtrl.text.trim());
                      if (nombreCtrl.text.trim().isEmpty ||
                          precio == null ||
                          precio <= 0) {
                        return;
                      }
                      setDialogState(() => guardando = true);
                      try {
                        final listaVars = vars.map((v) {
                          final int id = (v['id'] as num).toInt();
                          final int nuevoStock =
                              int.tryParse(stockCtrls[id]!.text.trim()) ?? 0;
                          return {
                            'id': id,
                            'stock': nuevoStock < 0 ? 0 : nuevoStock,
                            'precio_extra': v['precio_extra'] ?? 0.0,
                          };
                        }).toList();

                        await _servicio.actualizarProductoYStock(
                          productoId: productoId,
                          nombre: nombreCtrl.text,
                          descripcion: descCtrl.text,
                          precioBase: precio,
                          activo: activo,
                          variantesActualizadas: listaVars,
                        );
                        if (ctx.mounted) Navigator.pop(ctx, true);
                      } catch (e) {
                        setDialogState(() => guardando = false);
                        if (!mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text('Error al actualizar: $e'),
                            backgroundColor: Colors.red,
                          ),
                        );
                      }
                    },
              child: guardando
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white),
                    )
                  : const Text('Guardar Cambios'),
            ),
          ],
        ),
      ),
    );

    if (actualizado == true) {
      await _cargarTodo();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Producto actualizado correctamente'),
          backgroundColor: Colors.green,
        ),
      );
    }
  }

  Future<void> _confirmarEliminarProducto(FilaDB producto) async {
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Eliminar Producto'),
        content: Text(
          '¿Seguro que deseas eliminar definitivamente "${producto['nombre']}"?\n\n'
          'Nota: Si el producto ya fue comprado en alguna orden anterior, permanecerá pausado para conservar el historial de ventas.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );

    if (confirmar != true) return;

    try {
      final mensaje = await _servicio.eliminarProductoSeguro(producto);
      await _cargarTodo();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(mensaje), backgroundColor: _azulKlein),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('No se pudo eliminar: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  // =========================================================================
  // DIÁLOGOS CRUD DE CATEGORÍAS Y MARCAS
  // =========================================================================

  Future<void> _abrirDialogoCategoria({FilaDB? categoria}) async {
    final bool esEdicion = categoria != null;
    final nombreCtrl =
        TextEditingController(text: categoria?['nombre']?.toString() ?? '');
    final descCtrl = TextEditingController(
        text: categoria?['descripcion']?.toString() ?? '');
    bool guardando = false;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(esEdicion ? 'Editar Categoría' : 'Nueva Categoría'),
          content: SizedBox(
            width: 400,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nombreCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Nombre de la categoría *',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: descCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Descripción (opcional)',
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: guardando ? null : () => Navigator.pop(ctx, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: guardando
                  ? null
                  : () async {
                      if (nombreCtrl.text.trim().isEmpty) return;
                      setDialogState(() => guardando = true);
                      try {
                        if (esEdicion) {
                          await _servicio.actualizarCategoria(
                            id: (categoria['id'] as num).toInt(),
                            nombre: nombreCtrl.text,
                            descripcion: descCtrl.text,
                          );
                        } else {
                          await _servicio.crearCategoria(
                            nombre: nombreCtrl.text,
                            descripcion: descCtrl.text,
                          );
                        }
                        if (ctx.mounted) Navigator.pop(ctx, true);
                      } catch (e) {
                        setDialogState(() => guardando = false);
                        if (!mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                              content: Text('Error: $e'),
                              backgroundColor: Colors.red),
                        );
                      }
                    },
              child: const Text('Guardar'),
            ),
          ],
        ),
      ),
    );

    if (ok == true) await _cargarTodo();
  }

  Future<void> _eliminarCategoria(FilaDB cat) async {
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Eliminar Categoría'),
        content: Text('¿Deseas eliminar la categoría "${cat['nombre']}"?'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancelar')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );
    if (confirmar != true) return;

    try {
      await _servicio.eliminarCategoria((cat['id'] as num).toInt());
      await _cargarTodo();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
              'No se puede eliminar esta categoría porque tiene productos asociados.'),
          backgroundColor: Colors.orange,
        ),
      );
    }
  }

  Future<void> _abrirDialogoMarca({FilaDB? marca}) async {
    final bool esEdicion = marca != null;
    final nombreCtrl =
        TextEditingController(text: marca?['nombre']?.toString() ?? '');
    bool guardando = false;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(esEdicion ? 'Editar Marca' : 'Nueva Marca'),
          content: SizedBox(
            width: 380,
            child: TextField(
              controller: nombreCtrl,
              decoration: const InputDecoration(
                labelText: 'Nombre de la marca *',
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: guardando ? null : () => Navigator.pop(ctx, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: guardando
                  ? null
                  : () async {
                      if (nombreCtrl.text.trim().isEmpty) return;
                      setDialogState(() => guardando = true);
                      try {
                        if (esEdicion) {
                          await _servicio.actualizarMarca(
                            id: (marca['id'] as num).toInt(),
                            nombre: nombreCtrl.text,
                          );
                        } else {
                          await _servicio.crearMarca(nombreCtrl.text);
                        }
                        if (ctx.mounted) Navigator.pop(ctx, true);
                      } catch (e) {
                        setDialogState(() => guardando = false);
                      }
                    },
              child: const Text('Guardar'),
            ),
          ],
        ),
      ),
    );

    if (ok == true) await _cargarTodo();
  }

  Future<void> _eliminarMarca(FilaDB marca) async {
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Eliminar Marca'),
        content: Text('¿Deseas eliminar la marca "${marca['nombre']}"?'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancelar')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );
    if (confirmar != true) return;

    try {
      await _servicio.eliminarMarca((marca['id'] as num).toInt());
      await _cargarTodo();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
              'No se puede eliminar esta marca porque tiene productos asociados.'),
          backgroundColor: Colors.orange,
        ),
      );
    }
  }

  // =========================================================================
  // CONTENIDO DE LA SECCIÓN 0: CATÁLOGO (PRODUCTOS, CATEGORÍAS Y MARCAS)
  // =========================================================================

  Widget _construirSeccionCatalogo() {
    final int totalActivos =
        _productos.where((p) => p['activo'] == true).length;
    final int totalStockBajo = _productos
        .where((p) => p['activo'] == true && _tieneAlertaStockBajo(p))
        .length;
    final int totalPausados =
        _productos.where((p) => p['activo'] != true).length;

    final productosPorFiltro = _productos.where((p) {
      switch (_filtroCatalogo) {
        case FiltroStockCatalogoAdmin.activos:
          return p['activo'] == true;
        case FiltroStockCatalogoAdmin.stockBajo:
          return p['activo'] == true && _tieneAlertaStockBajo(p);
        case FiltroStockCatalogoAdmin.pausados:
          return p['activo'] != true;
      }
    }).toList();

    final productosFiltrados = _textoBusqueda.isEmpty
        ? productosPorFiltro
        : productosPorFiltro.where((p) {
            final nom = p['nombre'].toString().toLowerCase();
            final cat =
                (p['categorias']?['nombre'] ?? '').toString().toLowerCase();
            final mar =
                (p['marcas']?['nombre'] ?? '').toString().toLowerCase();
            return nom.contains(_textoBusqueda) ||
                cat.contains(_textoBusqueda) ||
                mar.contains(_textoBusqueda);
          }).toList();

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 880),
        child: _cargando
            ? const Center(child: CircularProgressIndicator())
            : Column(
                children: [
                  Container(
                    color: Colors.white,
                    child: TabBar(
                      controller: _tabCatalogoController,
                      indicatorColor: _naranjaPapaya,
                      indicatorWeight: 3,
                      labelColor: _azulKlein,
                      unselectedLabelColor: Colors.grey.shade600,
                      labelPadding: const EdgeInsets.symmetric(horizontal: 6),
                      labelStyle: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                      ),
                      unselectedLabelStyle: const TextStyle(
                        fontWeight: FontWeight.w500,
                        fontSize: 13,
                      ),
                      tabs: [
                        Tab(text: 'Productos ($totalActivos)'),
                        Tab(text: 'Categorías (${_categorias.length})'),
                        Tab(text: 'Marcas (${_marcas.length})'),
                      ],
                    ),
                  ),
                  Expanded(
                    child: TabBarView(
                      controller: _tabCatalogoController,
                      children: [
                        // SUBPESTAÑA 1: PRODUCTOS CON ALERTAS Y EDICIÓN RÁPIDA DE STOCK
                        Column(
                          children: [
                            Padding(
                              padding:
                                  const EdgeInsets.fromLTRB(16, 12, 16, 6),
                              child: TextField(
                                controller: _buscadorCtrl,
                                onChanged: (v) => setState(
                                    () => _textoBusqueda = v.toLowerCase()),
                                decoration: InputDecoration(
                                  hintText:
                                      'Buscar producto por nombre, categoría o marca...',
                                  prefixIcon: const Icon(Icons.search,
                                      color: _azulKlein),
                                  suffixIcon: _textoBusqueda.isNotEmpty
                                      ? IconButton(
                                          icon: const Icon(Icons.clear),
                                          onPressed: () {
                                            _buscadorCtrl.clear();
                                            setState(
                                                () => _textoBusqueda = '');
                                          },
                                        )
                                      : null,
                                ),
                              ),
                            ),

                            // SELECTOR CENTRALIZADO: ACTIVOS | STOCK BAJO (<=3) | PAUSADOS
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 12, vertical: 4),
                              child: Center(
                                child: SingleChildScrollView(
                                  scrollDirection: Axis.horizontal,
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      ChoiceChip(
                                        avatar: Icon(
                                          Icons.check_circle_outline,
                                          size: 16,
                                          color: _filtroCatalogo ==
                                                  FiltroStockCatalogoAdmin
                                                      .activos
                                              ? Colors.white
                                              : _azulKlein,
                                        ),
                                        label: Text(
                                          'Activos ($totalActivos)',
                                          style: TextStyle(
                                            fontWeight: FontWeight.bold,
                                            fontSize: 12.5,
                                            color: _filtroCatalogo ==
                                                    FiltroStockCatalogoAdmin
                                                        .activos
                                                ? Colors.white
                                                : Colors.black87,
                                          ),
                                        ),
                                        selected: _filtroCatalogo ==
                                            FiltroStockCatalogoAdmin.activos,
                                        selectedColor: _azulKlein,
                                        backgroundColor: Colors.white,
                                        showCheckmark: false,
                                        onSelected: (_) => setState(() =>
                                            _filtroCatalogo =
                                                FiltroStockCatalogoAdmin
                                                    .activos),
                                      ),
                                      const SizedBox(width: 8),
                                      ChoiceChip(
                                        avatar: Icon(
                                          Icons.warning_amber_rounded,
                                          size: 17,
                                          color: _filtroCatalogo ==
                                                  FiltroStockCatalogoAdmin
                                                      .stockBajo
                                              ? Colors.white
                                              : Colors.red.shade700,
                                        ),
                                        label: Text(
                                          'Stock bajo ≤$_umbralStockBajo ($totalStockBajo)',
                                          style: TextStyle(
                                            fontWeight: FontWeight.bold,
                                            fontSize: 12.5,
                                            color: _filtroCatalogo ==
                                                    FiltroStockCatalogoAdmin
                                                        .stockBajo
                                                ? Colors.white
                                                : (totalStockBajo > 0
                                                    ? Colors.red.shade800
                                                    : Colors.black87),
                                          ),
                                        ),
                                        selected: _filtroCatalogo ==
                                            FiltroStockCatalogoAdmin.stockBajo,
                                        selectedColor: Colors.red.shade700,
                                        backgroundColor: totalStockBajo > 0
                                            ? Colors.red.shade50
                                            : Colors.white,
                                        side: BorderSide(
                                          color: totalStockBajo > 0
                                              ? Colors.red.shade300
                                              : Colors.grey.shade300,
                                        ),
                                        showCheckmark: false,
                                        onSelected: (_) => setState(() =>
                                            _filtroCatalogo =
                                                FiltroStockCatalogoAdmin
                                                    .stockBajo),
                                      ),
                                      const SizedBox(width: 8),
                                      ChoiceChip(
                                        avatar: Icon(
                                          Icons.pause_circle_outline,
                                          size: 16,
                                          color: _filtroCatalogo ==
                                                  FiltroStockCatalogoAdmin
                                                      .pausados
                                              ? Colors.white
                                              : Colors.grey.shade700,
                                        ),
                                        label: Text(
                                          'Pausados ($totalPausados)',
                                          style: TextStyle(
                                            fontWeight: FontWeight.bold,
                                            fontSize: 12.5,
                                            color: _filtroCatalogo ==
                                                    FiltroStockCatalogoAdmin
                                                        .pausados
                                                ? Colors.white
                                                : Colors.black87,
                                          ),
                                        ),
                                        selected: _filtroCatalogo ==
                                            FiltroStockCatalogoAdmin.pausados,
                                        selectedColor: Colors.grey.shade800,
                                        backgroundColor: Colors.white,
                                        showCheckmark: false,
                                        onSelected: (_) => setState(() =>
                                            _filtroCatalogo =
                                                FiltroStockCatalogoAdmin
                                                    .pausados),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),

                            Expanded(
                              child: RefreshIndicator(
                                onRefresh: _cargarTodo,
                                child: productosFiltrados.isEmpty
                                    ? ListView(
                                        physics:
                                            const AlwaysScrollableScrollPhysics(),
                                        children: [
                                          SizedBox(
                                            height: MediaQuery.of(context)
                                                    .size
                                                    .height *
                                                0.35,
                                            child: Center(
                                              child: Text(
                                                _filtroCatalogo ==
                                                        FiltroStockCatalogoAdmin
                                                            .stockBajo
                                                    ? '¡Excelente! Ningún producto activo tiene stock bajo.'
                                                    : _filtroCatalogo ==
                                                            FiltroStockCatalogoAdmin
                                                                .pausados
                                                        ? 'No tienes productos pausados.'
                                                        : 'No hay productos activos para mostrar.',
                                                textAlign: TextAlign.center,
                                                style: const TextStyle(
                                                    color: Colors.grey),
                                              ),
                                            ),
                                          ),
                                        ],
                                      )
                                    : ListView.separated(
                                        physics:
                                            const AlwaysScrollableScrollPhysics(),
                                        padding: const EdgeInsets.fromLTRB(
                                            16, 6, 16, 104),
                                        itemCount: productosFiltrados.length,
                                        separatorBuilder: (_, __) =>
                                            const SizedBox(height: 10),
                                        itemBuilder: (context, index) {
                                          final prod =
                                              productosFiltrados[index];
                                          final int productoId =
                                              (prod['id'] as num).toInt();
                                          final urlPortada =
                                              _obtenerPortada(prod);
                                          final stockTotal =
                                              _calcularStockTotal(prod);
                                          final cantFotos =
                                              (prod['imagenes_producto']
                                                          as List?)
                                                      ?.length ??
                                                  0;
                                          final categoria =
                                              prod['categorias']?['nombre'] ??
                                                  '';
                                          final marca =
                                              prod['marcas']?['nombre'] ?? '';
                                          final bool estaActivo =
                                              prod['activo'] == true;
                                          final bool alertaStock =
                                              _tieneAlertaStockBajo(prod);
                                          final bool todoAgotado =
                                              _estaTotalmenteAgotado(prod);
                                          final bool cambiandoEstado =
                                              _productosCambiandoEstado
                                                  .contains(productoId);
                                          final variantes = List<FilaDB>.from(
                                              prod['variantes_producto'] ?? []);

                                          return Card(
                                            shape: RoundedRectangleBorder(
                                              borderRadius:
                                                  BorderRadius.circular(14),
                                              side: BorderSide(
                                                color: (estaActivo &&
                                                        alertaStock)
                                                    ? Colors.red.shade300
                                                    : Colors.transparent,
                                                width: (estaActivo &&
                                                        alertaStock)
                                                    ? 1.4
                                                    : 0,
                                              ),
                                            ),
                                            child: Padding(
                                              padding: const EdgeInsets.all(12),
                                              child: Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  // FILA 1: IMAGEN + TÍTULO COMPLETO + DATOS
                                                  Row(
                                                    crossAxisAlignment:
                                                        CrossAxisAlignment
                                                            .start,
                                                    children: [
                                                      ClipRRect(
                                                        borderRadius:
                                                            BorderRadius
                                                                .circular(10),
                                                        child: urlPortada
                                                                .isNotEmpty
                                                            ? Image.network(
                                                                urlPortada,
                                                                width: 68,
                                                                height: 68,
                                                                fit: BoxFit
                                                                    .cover)
                                                            : Container(
                                                                width: 68,
                                                                height: 68,
                                                                color: Colors
                                                                    .grey
                                                                    .shade200,
                                                                child: const Icon(
                                                                    Icons
                                                                        .image_not_supported),
                                                              ),
                                                      ),
                                                      const SizedBox(width: 12),
                                                      Expanded(
                                                        child: Column(
                                                          crossAxisAlignment:
                                                              CrossAxisAlignment
                                                                  .start,
                                                          children: [
                                                            Text(
                                                              prod['nombre']
                                                                  .toString(),
                                                              maxLines: 3,
                                                              overflow:
                                                                  TextOverflow
                                                                      .ellipsis,
                                                              style:
                                                                  const TextStyle(
                                                                fontWeight:
                                                                    FontWeight
                                                                        .bold,
                                                                fontSize: 15.5,
                                                                height: 1.25,
                                                              ),
                                                            ),
                                                            const SizedBox(
                                                                height: 4),
                                                            Text(
                                                              '$categoria • $marca',
                                                              maxLines: 1,
                                                              overflow:
                                                                  TextOverflow
                                                                      .ellipsis,
                                                              style: TextStyle(
                                                                fontSize: 12.5,
                                                                color: Colors
                                                                    .grey
                                                                    .shade700,
                                                              ),
                                                            ),
                                                            const SizedBox(
                                                                height: 2),
                                                            Text(
                                                              'Bs. ${prod['precio_base']} • $cantFotos fotos • Total: $stockTotal unid.',
                                                              style: TextStyle(
                                                                fontSize: 12.5,
                                                                fontWeight:
                                                                    FontWeight
                                                                        .w600,
                                                                color: Colors
                                                                    .grey
                                                                    .shade800,
                                                              ),
                                                            ),
                                                          ],
                                                        ),
                                                      ),
                                                    ],
                                                  ),

                                                  // SECCIÓN DE INVENTARIO RÁPIDO POR VARIANTE (+ / -)
                                                  if (variantes.isNotEmpty) ...[
                                                    const SizedBox(height: 10),
                                                    Container(
                                                      padding:
                                                          const EdgeInsets.all(
                                                              8),
                                                      decoration: BoxDecoration(
                                                        color: const Color(
                                                            0xFFF8FAFC),
                                                        borderRadius:
                                                            BorderRadius
                                                                .circular(10),
                                                        border: Border.all(
                                                            color: Colors.grey
                                                                .shade200),
                                                      ),
                                                      child: Column(
                                                        crossAxisAlignment:
                                                            CrossAxisAlignment
                                                                .start,
                                                        children: [
                                                          Text(
                                                            'Inventario rápido por talla / color:',
                                                            style: TextStyle(
                                                              fontSize: 11.5,
                                                              fontWeight:
                                                                  FontWeight
                                                                      .w700,
                                                              color: Colors.grey
                                                                  .shade700,
                                                            ),
                                                          ),
                                                          const SizedBox(
                                                              height: 6),
                                                          ...variantes.map((v) {
                                                            final int varId =
                                                                (v['id'] as num)
                                                                    .toInt();
                                                            final int stockVar =
                                                                (v['stock']
                                                                            as num?)
                                                                        ?.toInt() ??
                                                                    0;
                                                            final bool esBajo =
                                                                stockVar <=
                                                                    _umbralStockBajo;
                                                            final bool
                                                                estaAgotado =
                                                                stockVar == 0;
                                                            final bool
                                                                ocupado =
                                                                _variantesActualizando
                                                                    .contains(
                                                                        varId);

                                                            final String talla =
                                                                (v['talla'] ??
                                                                        '')
                                                                    .toString()
                                                                    .trim();
                                                            final String color =
                                                                (v['color'] ??
                                                                        '')
                                                                    .toString()
                                                                    .trim();
                                                            final String
                                                                etiquetaVar =
                                                                (talla.isEmpty &&
                                                                        color
                                                                            .isEmpty)
                                                                    ? 'Estándar'
                                                                    : '$talla $color'
                                                                        .trim();

                                                            return Padding(
                                                              padding:
                                                                  const EdgeInsets
                                                                      .only(
                                                                      bottom:
                                                                          4),
                                                              child: Row(
                                                                children: [
                                                                  Icon(
                                                                    esBajo
                                                                        ? Icons
                                                                            .error_outline
                                                                        : Icons
                                                                            .check_circle,
                                                                    size: 16,
                                                                    color: esBajo
                                                                        ? Colors
                                                                            .red
                                                                            .shade700
                                                                        : Colors
                                                                            .green
                                                                            .shade600,
                                                                  ),
                                                                  const SizedBox(
                                                                      width: 6),
                                                                  Expanded(
                                                                    child: Text(
                                                                      etiquetaVar,
                                                                      style:
                                                                          TextStyle(
                                                                        fontSize:
                                                                            13,
                                                                        fontWeight: esBajo
                                                                            ? FontWeight.w700
                                                                            : FontWeight.w500,
                                                                        color: esBajo
                                                                            ? Colors.red.shade900
                                                                            : Colors.black87,
                                                                      ),
                                                                    ),
                                                                  ),
                                                                  if (estaAgotado)
                                                                    Container(
                                                                      margin: const EdgeInsets
                                                                          .only(
                                                                          right:
                                                                              6),
                                                                      padding: const EdgeInsets
                                                                          .symmetric(
                                                                          horizontal:
                                                                              6,
                                                                          vertical:
                                                                              2),
                                                                      decoration:
                                                                          BoxDecoration(
                                                                        color: Colors
                                                                            .red
                                                                            .shade700,
                                                                        borderRadius:
                                                                            BorderRadius.circular(6),
                                                                      ),
                                                                      child:
                                                                          const Text(
                                                                        'AGOTADO',
                                                                        style:
                                                                            TextStyle(
                                                                          color:
                                                                              Colors.white,
                                                                          fontSize:
                                                                              9.5,
                                                                          fontWeight:
                                                                              FontWeight.bold,
                                                                        ),
                                                                      ),
                                                                    )
                                                                  else if (esBajo)
                                                                    Container(
                                                                      margin: const EdgeInsets
                                                                          .only(
                                                                          right:
                                                                              6),
                                                                      padding: const EdgeInsets
                                                                          .symmetric(
                                                                          horizontal:
                                                                              6,
                                                                          vertical:
                                                                              2),
                                                                      decoration:
                                                                          BoxDecoration(
                                                                        color: Colors
                                                                            .red
                                                                            .shade100,
                                                                        borderRadius:
                                                                            BorderRadius.circular(6),
                                                                      ),
                                                                      child:
                                                                          Text(
                                                                        'BAJO',
                                                                        style:
                                                                            TextStyle(
                                                                          color:
                                                                              Colors.red.shade900,
                                                                          fontSize:
                                                                              9.5,
                                                                          fontWeight:
                                                                              FontWeight.bold,
                                                                        ),
                                                                      ),
                                                                    ),
                                                                  // Botón -
                                                                  InkWell(
                                                                    onTap: (ocupado ||
                                                                            stockVar <=
                                                                                0)
                                                                        ? null
                                                                        : () => _ajustarStockRapido(
                                                                              producto: prod,
                                                                              variante: v,
                                                                              delta: -1,
                                                                            ),
                                                                    borderRadius:
                                                                        BorderRadius.circular(
                                                                            6),
                                                                    child:
                                                                        Container(
                                                                      width: 28,
                                                                      height:
                                                                          28,
                                                                      decoration:
                                                                          BoxDecoration(
                                                                        color: stockVar >
                                                                                0
                                                                            ? Colors.white
                                                                            : Colors.grey.shade200,
                                                                        borderRadius:
                                                                            BorderRadius.circular(6),
                                                                        border: Border.all(
                                                                            color:
                                                                                Colors.grey.shade400),
                                                                      ),
                                                                      child: Icon(
                                                                          Icons
                                                                              .remove,
                                                                          size:
                                                                              16,
                                                                          color: stockVar > 0
                                                                              ? Colors.black87
                                                                              : Colors.grey),
                                                                    ),
                                                                  ),
                                                                  SizedBox(
                                                                    width: 34,
                                                                    child: Text(
                                                                      '$stockVar',
                                                                      textAlign:
                                                                          TextAlign
                                                                              .center,
                                                                      style:
                                                                          TextStyle(
                                                                        fontWeight:
                                                                            FontWeight.w800,
                                                                        fontSize:
                                                                            13.5,
                                                                        color: esBajo
                                                                            ? Colors.red.shade800
                                                                            : _azulKlein,
                                                                      ),
                                                                    ),
                                                                  ),
                                                                  // Botón +
                                                                  InkWell(
                                                                    onTap: ocupado
                                                                        ? null
                                                                        : () => _ajustarStockRapido(
                                                                              producto: prod,
                                                                              variante: v,
                                                                              delta: 1,
                                                                            ),
                                                                    borderRadius:
                                                                        BorderRadius.circular(
                                                                            6),
                                                                    child:
                                                                        Container(
                                                                      width: 28,
                                                                      height:
                                                                          28,
                                                                      decoration:
                                                                          BoxDecoration(
                                                                        color:
                                                                            _azulKlein,
                                                                        borderRadius:
                                                                            BorderRadius.circular(6),
                                                                      ),
                                                                      child: const Icon(
                                                                          Icons
                                                                              .add,
                                                                          size:
                                                                              16,
                                                                          color:
                                                                              Colors.white),
                                                                    ),
                                                                  ),
                                                                ],
                                                              ),
                                                            );
                                                          }),
                                                        ],
                                                      ),
                                                    ),
                                                  ],

                                                  const Divider(height: 18),
                                                  // FILA 2: ESTADO + ACCIONES RÁPIDAS (SIN REDUNDANCIA)
                                                  Wrap(
                                                    alignment: WrapAlignment
                                                        .spaceBetween,
                                                    crossAxisAlignment:
                                                        WrapCrossAlignment
                                                            .center,
                                                    spacing: 6,
                                                    runSpacing: 6,
                                                    children: [
                                                      Row(
                                                        mainAxisSize:
                                                            MainAxisSize.min,
                                                        children: [
                                                          Container(
                                                            padding:
                                                                const EdgeInsets
                                                                    .symmetric(
                                                                    horizontal:
                                                                        10,
                                                                    vertical:
                                                                        4),
                                                            decoration:
                                                                BoxDecoration(
                                                              color: estaActivo
                                                                  ? Colors.green
                                                                      .shade100
                                                                  : Colors.grey
                                                                      .shade300,
                                                              borderRadius:
                                                                  BorderRadius
                                                                      .circular(
                                                                          12),
                                                            ),
                                                            child: Text(
                                                              estaActivo
                                                                  ? 'Activo'
                                                                  : 'Pausado',
                                                              style: TextStyle(
                                                                fontSize: 12,
                                                                fontWeight:
                                                                    FontWeight
                                                                        .bold,
                                                                color: estaActivo
                                                                    ? Colors
                                                                        .green
                                                                        .shade800
                                                                    : Colors
                                                                        .black54,
                                                              ),
                                                            ),
                                                          ),
                                                          if (estaActivo &&
                                                              alertaStock) ...[
                                                            const SizedBox(
                                                                width: 6),
                                                            Container(
                                                              padding:
                                                                  const EdgeInsets
                                                                      .symmetric(
                                                                      horizontal:
                                                                          8,
                                                                      vertical:
                                                                          4),
                                                              decoration:
                                                                  BoxDecoration(
                                                                color: Colors
                                                                    .red
                                                                    .shade100,
                                                                borderRadius:
                                                                    BorderRadius
                                                                        .circular(
                                                                            12),
                                                              ),
                                                              child: Row(
                                                                mainAxisSize:
                                                                    MainAxisSize
                                                                        .min,
                                                                children: [
                                                                  Icon(
                                                                    Icons
                                                                        .warning_amber_rounded,
                                                                    size: 14,
                                                                    color: Colors
                                                                        .red
                                                                        .shade800,
                                                                  ),
                                                                  const SizedBox(
                                                                      width: 4),
                                                                  Text(
                                                                    todoAgotado
                                                                        ? 'Sin stock'
                                                                        : 'Stock bajo',
                                                                    style:
                                                                        TextStyle(
                                                                      fontSize:
                                                                          11.5,
                                                                      fontWeight:
                                                                          FontWeight
                                                                              .bold,
                                                                      color: Colors
                                                                          .red
                                                                          .shade900,
                                                                    ),
                                                                  ),
                                                                ],
                                                              ),
                                                            ),
                                                          ],
                                                        ],
                                                      ),
                                                      Row(
                                                        mainAxisSize:
                                                            MainAxisSize.min,
                                                        children: [
                                                          // Pausar / Activar rápido
                                                          TextButton.icon(
                                                            onPressed:
                                                                cambiandoEstado
                                                                    ? null
                                                                    : () =>
                                                                        _alternarEstadoProductoRapido(
                                                                            prod),
                                                            style: TextButton
                                                                .styleFrom(
                                                              padding:
                                                                  const EdgeInsets
                                                                      .symmetric(
                                                                      horizontal:
                                                                          8),
                                                              foregroundColor:
                                                                  estaActivo
                                                                      ? Colors
                                                                          .orange
                                                                          .shade800
                                                                      : Colors
                                                                          .green
                                                                          .shade700,
                                                            ),
                                                            icon: Icon(
                                                              estaActivo
                                                                  ? Icons
                                                                      .pause_circle_outline
                                                                  : Icons
                                                                      .play_circle_outline,
                                                              size: 18,
                                                            ),
                                                            label: Text(
                                                              estaActivo
                                                                  ? 'Pausar'
                                                                  : 'Activar',
                                                              style:
                                                                  const TextStyle(
                                                                fontWeight:
                                                                    FontWeight
                                                                        .bold,
                                                                fontSize: 12.5,
                                                              ),
                                                            ),
                                                          ),
                                                          const SizedBox(
                                                              width: 4),
                                                          OutlinedButton.icon(
                                                            onPressed: () =>
                                                                _abrirDialogoEditar(
                                                                    prod),
                                                            icon: const Icon(
                                                              Icons
                                                                  .edit_outlined,
                                                              size: 17,
                                                              color: _azulKlein,
                                                            ),
                                                            label: const Text(
                                                                'Editar'),
                                                          ),
                                                          // Eliminar solo visible en Pausados
                                                          if (!estaActivo) ...[
                                                            const SizedBox(
                                                                width: 4),
                                                            IconButton(
                                                              icon: const Icon(
                                                                Icons
                                                                    .delete_outline,
                                                                color:
                                                                    Colors.red,
                                                              ),
                                                              tooltip:
                                                                  'Eliminar definitivamente',
                                                              onPressed: () =>
                                                                  _confirmarEliminarProducto(
                                                                      prod),
                                                            ),
                                                          ],
                                                        ],
                                                      ),
                                                    ],
                                                  ),
                                                ],
                                              ),
                                            ),
                                          );
                                        },
                                      ),
                              ),
                            ),
                          ],
                        ),

                        // SUBPESTAÑA 2: CATEGORÍAS
                        ListView.separated(
                          padding: const EdgeInsets.fromLTRB(16, 16, 16, 104),
                          itemCount: _categorias.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(height: 8),
                          itemBuilder: (context, idx) {
                            final cat = _categorias[idx];
                            return Card(
                              child: ListTile(
                                leading: CircleAvatar(
                                  backgroundColor:
                                      _azulKlein.withValues(alpha: 0.10),
                                  child: const Icon(Icons.category,
                                      color: _azulKlein),
                                ),
                                title: Text(cat['nombre'].toString(),
                                    style: const TextStyle(
                                        fontWeight: FontWeight.bold)),
                                subtitle: Text(
                                  (cat['descripcion'] ?? '').toString().isEmpty
                                      ? 'Sin descripción'
                                      : cat['descripcion'].toString(),
                                ),
                                trailing: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    IconButton(
                                      icon: const Icon(Icons.edit_outlined,
                                          color: _azulKlein),
                                      onPressed: () =>
                                          _abrirDialogoCategoria(
                                              categoria: cat),
                                    ),
                                    IconButton(
                                      icon: const Icon(Icons.delete_outline,
                                          color: Colors.red),
                                      onPressed: () => _eliminarCategoria(cat),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),

                        // SUBPESTAÑA 3: MARCAS
                        ListView.separated(
                          padding: const EdgeInsets.fromLTRB(16, 16, 16, 104),
                          itemCount: _marcas.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(height: 8),
                          itemBuilder: (context, idx) {
                            final mrc = _marcas[idx];
                            return Card(
                              child: ListTile(
                                leading: CircleAvatar(
                                  backgroundColor:
                                      _naranjaPapaya.withValues(alpha: 0.12),
                                  child: const Icon(Icons.sell,
                                      color: _naranjaPapaya),
                                ),
                                title: Text(mrc['nombre'].toString(),
                                    style: const TextStyle(
                                        fontWeight: FontWeight.bold)),
                                trailing: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    IconButton(
                                      icon: const Icon(Icons.edit_outlined,
                                          color: _azulKlein),
                                      onPressed: () =>
                                          _abrirDialogoMarca(marca: mrc),
                                    ),
                                    IconButton(
                                      icon: const Icon(Icons.delete_outline,
                                          color: Colors.red),
                                      onPressed: () => _eliminarMarca(mrc),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                ],
              ),
      ),
    );
  }

  Map<String, String> _datosEncabezadoAdmin() {
    switch (_seccionAdmin) {
      case 1:
        return {
          'titulo': 'Gestión de Pedidos y Pagos',
          'descripcion':
              'Valida comprobantes QR, actualiza estados y notifica por WhatsApp',
        };
      case 2:
        return {
          'titulo': 'Métricas y Reportes',
          'descripcion':
              'Resumen de ingresos, alertas de inventario y exportación CSV',
        };
      case 3:
        return {
          'titulo': 'Usuarios y Clientes',
          'descripcion':
              'Administra cuentas registradas y permisos de administrador',
        };
      default:
        return {
          'titulo': 'Catálogo e Inventario',
          'descripcion':
              'Administra productos, fotos, stock, categorías y marcas',
        };
    }
  }

  Widget? _construirBotonFlotante() {
    if (_seccionAdmin != 0) return null;

    switch (_tabCatalogoController.index) {
      case 1:
        return FloatingActionButton.extended(
          backgroundColor: _naranjaPapaya,
          foregroundColor: Colors.white,
          onPressed: () => _abrirDialogoCategoria(),
          icon: const Icon(Icons.add),
          label: const Text('Nueva Categoría',
              style: TextStyle(fontWeight: FontWeight.bold)),
        );
      case 2:
        return FloatingActionButton.extended(
          backgroundColor: _naranjaPapaya,
          foregroundColor: Colors.white,
          onPressed: () => _abrirDialogoMarca(),
          icon: const Icon(Icons.add),
          label: const Text('Nueva Marca',
              style: TextStyle(fontWeight: FontWeight.bold)),
        );
      default:
        return FloatingActionButton.extended(
          backgroundColor: _naranjaPapaya,
          foregroundColor: Colors.white,
          onPressed: () async {
            final creado = await Navigator.push<bool>(
              context,
              MaterialPageRoute(builder: (_) => const PantallaNuevoProducto()),
            );
            if (creado == true) _cargarTodo();
          },
          icon: const Icon(Icons.add),
          label: const Text('Nuevo Producto',
              style: TextStyle(fontWeight: FontWeight.bold)),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final encabezado = _datosEncabezadoAdmin();

    return Scaffold(
      // 1. APP BAR UNIFICADA CON LOGO TODOCLICK + NOMBRE ADMIN + MENÚ
      appBar: AppBar(
        backgroundColor: Colors.white,
        foregroundColor: _azulKlein,
        elevation: 0,
        scrolledUnderElevation: 0,
        titleSpacing: 12,
        title: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: _azulKlein.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.touch_app_rounded,
                  color: _naranjaPapaya,
                  size: 20,
                ),
              ),
              const SizedBox(width: 8),
              RichText(
                text: TextSpan(
                  children: [
                    TextSpan(
                      text: 'Todo',
                      style: GoogleFonts.poppins(
                        fontSize: 22,
                        fontWeight: FontWeight.w900,
                        color: _azulKlein,
                        letterSpacing: -0.8,
                      ),
                    ),
                    TextSpan(
                      text: 'Click',
                      style: GoogleFonts.playball(
                        fontSize: 26,
                        fontWeight: FontWeight.bold,
                        color: _naranjaPapaya,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: _azulKlein,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  _nombreAdmin.isNotEmpty
                      ? 'Admin: $_nombreAdmin'
                      : 'ADMIN',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 10.5,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 0.3,
                  ),
                ),
              ),
            ],
          ),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.qr_code_2, color: _naranjaPapaya),
            tooltip: 'Configurar QR de Pago',
            onPressed: _abrirDialogoConfigurarQr,
          ),
          IconButton(
            icon: const Icon(Icons.storefront_outlined, color: _azulKlein),
            tooltip: 'Ver Tienda Pública',
            onPressed: () => context.go('/catalogo'),
          ),
          PopupMenuButton<String>(
            icon: const Icon(Icons.menu, color: _azulKlein),
            tooltip: 'Opciones Admin',
            onSelected: (opcion) async {
              if (opcion == 'qr') {
                await _abrirDialogoConfigurarQr();
              } else if (opcion == 'tienda') {
                context.go('/catalogo');
              } else if (opcion == 'recargar') {
                await _cargarTodo();
              } else if (opcion == 'salir') {
                await ServicioAutenticacion().cerrarSesion();
                if (context.mounted) context.go('/login');
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(
                value: 'qr',
                child: Row(
                  children: [
                    Icon(Icons.qr_code_2, color: _naranjaPapaya),
                    SizedBox(width: 10),
                    Text('Configurar QR de Pago'),
                  ],
                ),
              ),
              PopupMenuItem(
                value: 'tienda',
                child: Row(
                  children: [
                    Icon(Icons.storefront, color: _azulKlein),
                    SizedBox(width: 10),
                    Text('Ir a Tienda Pública'),
                  ],
                ),
              ),
              PopupMenuItem(
                value: 'recargar',
                child: Row(
                  children: [
                    Icon(Icons.refresh, color: _azulKlein),
                    SizedBox(width: 10),
                    Text('Actualizar Datos'),
                  ],
                ),
              ),
              PopupMenuDivider(),
              PopupMenuItem(
                value: 'salir',
                child: Row(
                  children: [
                    Icon(Icons.logout, color: Colors.red),
                    SizedBox(width: 10),
                    Text('Cerrar Sesión', style: TextStyle(color: Colors.red)),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),

      // 2. HEADER CONTEXTUAL + 3. BODY DE SECCIÓN ACTIVA
      body: Column(
        children: [
          Container(
            width: double.infinity,
            decoration: const BoxDecoration(
              color: _azulKlein,
              borderRadius: BorderRadius.vertical(bottom: Radius.circular(20)),
            ),
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 880),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      encabezado['titulo']!,
                      style: GoogleFonts.poppins(
                        color: Colors.white,
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      encabezado['descripcion']!,
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Expanded(
            child: IndexedStack(
              index: _seccionAdmin,
              children: [
                _construirSeccionCatalogo(),
                const PantallaPedidosAdmin(incrustadoEnPanel: true),
                PantallaDashboardAdmin(
                  incrustadoEnPanel: true,
                  refrescarNotifier: _syncMetricasNotifier,
                ),
                const PantallaUsuariosAdmin(incrustadoEnPanel: true),
              ],
            ),
          ),
        ],
      ),

      // 4. FAB CONTEXTUAL
      floatingActionButton: _construirBotonFlotante(),

      // 5. BOTTOM NAVBAR PERSISTENTE DEL ADMINISTRADOR
      bottomNavigationBar: NavigationBar(
        selectedIndex: _seccionAdmin,
        onDestinationSelected: (idx) {
          setState(() => _seccionAdmin = idx);
          if (idx == 2) {
            _notificarCambioAMetricas();
          }
        },
        backgroundColor: Colors.white,
        indicatorColor: _azulKlein.withValues(alpha: 0.14),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.inventory_2_outlined),
            selectedIcon: Icon(Icons.inventory_2, color: _azulKlein),
            label: 'Catálogo',
          ),
          NavigationDestination(
            icon: Icon(Icons.receipt_long_outlined),
            selectedIcon: Icon(Icons.receipt_long, color: _azulKlein),
            label: 'Pedidos',
          ),
          NavigationDestination(
            icon: Icon(Icons.bar_chart_outlined),
            selectedIcon: Icon(Icons.bar_chart, color: _naranjaPapaya),
            label: 'Métricas',
          ),
          NavigationDestination(
            icon: Icon(Icons.people_outline),
            selectedIcon: Icon(Icons.people, color: _azulKlein),
            label: 'Usuarios',
          ),
        ],
      ),
    );
  }
}