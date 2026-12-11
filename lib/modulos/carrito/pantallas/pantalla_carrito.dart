import 'dart:async';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../nucleo/servicios/servicio_configuracion_pago.dart';
import '../../../nucleo/servicios/servicio_direcciones_osm.dart';
import '../../pedidos/servicios/servicio_pedidos.dart';
import '../proveedores/proveedor_carrito.dart';

class PantallaCarrito extends StatefulWidget {
  const PantallaCarrito({super.key});

  @override
  State<PantallaCarrito> createState() => _PantallaCarritoState();
}

class _PantallaCarritoState extends State<PantallaCarrito> {
  final _servicioPedidos = ServicioPedidos();
  final _servicioConfigPago = ServicioConfiguracionPago();
  final _servicioOsm = ServicioDireccionesOsm();
  final _selectorImagen = ImagePicker();

  static const Color _azulKlein = Color(0xFF0033AA);
  static const Color _naranjaPapaya = Color(0xFFFF7711);

  List<FilaPedidoDB> _direcciones = [];
  int? _direccionSeleccionada;
  int _metodoPagoId = 1; // 1 = QR, 2 = Contra Entrega
  XFile? _archivoComprobante;
  Uint8List? _bytesComprobante;

  String _banco = 'Banco Nacional de Bolivia';
  String _titular = 'Freddy Eulogio Quispe Beltran';
  String? _qrUrl;

  bool _cargandoDatos = true;
  bool _procesandoCompra = false;

  @override
  void initState() {
    super.initState();
    _cargarDatosIniciales();
  }

  Future<void> _cargarDatosIniciales() async {
    try {
      final dirs = await _servicioPedidos.obtenerMisDirecciones();
      final cfgPago = await _servicioConfigPago.obtenerConfiguracionPago();
      if (!mounted) return;
      setState(() {
        _direcciones = dirs;
        if (_direcciones.isNotEmpty) {
          _direccionSeleccionada = (_direcciones.first['id'] as num).toInt();
        }
        _banco = cfgPago['banco']?.toString() ?? 'Banco Nacional de Bolivia';
        _titular =
            cfgPago['titular']?.toString() ?? 'Freddy Eulogio Quispe Beltran';
        _qrUrl = cfgPago['qr_url']?.toString();
        _cargandoDatos = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _cargandoDatos = false);
    }
  }

  Future<void> _abrirDialogoNuevaDireccion() async {
    String ciudadElegida = 'El Alto';
    final buscadorOsmCtrl = TextEditingController();
    final zonaCtrl = TextEditingController();
    final calleCtrl = TextEditingController();
    final refCtrl = TextEditingController();
    bool guardandoDir = false;

    List<SugerenciaDireccionBolivia> sugerencias = [];
    bool buscandoOsm = false;
    String? mensajeEstadoOsm;
    Timer? debounce;

    final ciudadesBolivia = [
      'El Alto',
      'La Paz',
      'Cochabamba',
      'Santa Cruz',
      'Oruro',
      'Potosí',
      'Sucre',
      'Tarija',
      'Trinidad',
      'Cobija',
    ];

    final creada = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          void consultarOsm(String texto) {
            debounce?.cancel();
            if (texto.trim().length < 3) {
              setDialogState(() {
                sugerencias = [];
                buscandoOsm = false;
                mensajeEstadoOsm = null;
              });
              return;
            }
            setDialogState(() {
              buscandoOsm = true;
              mensajeEstadoOsm = null;
            });
            debounce = Timer(const Duration(milliseconds: 500), () async {
              try {
                final res = await _servicioOsm.buscarDireccionesBolivia(
                  texto,
                  ciudadPreferida: ciudadElegida,
                );
                if (!ctx.mounted) return;
                setDialogState(() {
                  sugerencias = res;
                  buscandoOsm = false;
                  mensajeEstadoOsm = res.isEmpty
                      ? 'No se encontraron lugares con "$texto". Prueba con una avenida o plaza cercana.'
                      : null;
                });
              } catch (e) {
                if (!ctx.mounted) return;
                setDialogState(() {
                  buscandoOsm = false;
                  mensajeEstadoOsm = 'No se pudo consultar el mapa: $e';
                });
              }
            });
          }

          return AlertDialog(
            insetPadding:
                const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
            titlePadding: const EdgeInsets.fromLTRB(18, 16, 18, 8),
            contentPadding: const EdgeInsets.fromLTRB(18, 8, 18, 8),
            actionsPadding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
            title: const Row(
              children: [
                Icon(Icons.add_location_alt, color: _azulKlein, size: 22),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Nueva Dirección de Entrega',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
            content: SizedBox(
              width: 460,
              child: SingleChildScrollView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // BUSCADOR INTELIGENTE OPENSTREETMAP BOLIVIA
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: _azulKlein.withValues(alpha: 0.05),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                            color: _azulKlein.withValues(alpha: 0.18)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Row(
                            children: [
                              Icon(Icons.travel_explore,
                                  size: 16, color: _naranjaPapaya),
                              SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  'Buscar dirección en Bolivia (OpenStreetMap)',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                    color: _azulKlein,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          TextField(
                            controller: buscadorOsmCtrl,
                            onChanged: consultarOsm,
                            scrollPadding: const EdgeInsets.only(bottom: 140),
                            decoration: InputDecoration(
                              hintText:
                                  'Ej. Juan Pablo II, Ceja, Prado, Satélite...',
                              isDense: true,
                              prefixIcon: const Icon(Icons.search, size: 20),
                              suffixIcon: buscandoOsm
                                  ? const Padding(
                                      padding: EdgeInsets.all(10),
                                      child: SizedBox(
                                        width: 16,
                                        height: 16,
                                        child: CircularProgressIndicator(
                                            strokeWidth: 2),
                                      ),
                                    )
                                  : (buscadorOsmCtrl.text.isNotEmpty
                                      ? IconButton(
                                          icon: const Icon(Icons.clear,
                                              size: 18),
                                          onPressed: () {
                                            buscadorOsmCtrl.clear();
                                            setDialogState(() {
                                              sugerencias = [];
                                              mensajeEstadoOsm = null;
                                            });
                                          },
                                        )
                                      : null),
                            ),
                          ),
                          if (mensajeEstadoOsm != null) ...[
                            const SizedBox(height: 6),
                            Text(
                              mensajeEstadoOsm!,
                              style: TextStyle(
                                fontSize: 11.5,
                                color: Colors.grey.shade700,
                              ),
                            ),
                          ],
                          if (sugerencias.isNotEmpty) ...[
                            const SizedBox(height: 6),
                            Container(
                              constraints: const BoxConstraints(maxHeight: 150),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(10),
                                border:
                                    Border.all(color: Colors.grey.shade300),
                              ),
                              child: ListView.separated(
                                shrinkWrap: true,
                                itemCount: sugerencias.length,
                                separatorBuilder: (_, __) =>
                                    const Divider(height: 1),
                                itemBuilder: (_, idx) {
                                  final sug = sugerencias[idx];
                                  return ListTile(
                                    dense: true,
                                    leading: const Icon(Icons.place,
                                        color: _naranjaPapaya, size: 20),
                                    title: Text(
                                      sug.etiquetaCompleta,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(fontSize: 12),
                                    ),
                                    onTap: () {
                                      setDialogState(() {
                                        if (ciudadesBolivia
                                            .contains(sug.ciudad)) {
                                          ciudadElegida = sug.ciudad;
                                        }
                                        if (sug.zonaBarrio.isNotEmpty) {
                                          zonaCtrl.text = sug.zonaBarrio;
                                        }
                                        if (sug.calleAvenida.isNotEmpty) {
                                          calleCtrl.text = sug.calleAvenida;
                                        }
                                        sugerencias = [];
                                        mensajeEstadoOsm =
                                            '✓ Dirección cargada. Completa el número de puerta o referencia si falta.';
                                      });
                                    },
                                  );
                                },
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      value: ciudadElegida,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Ciudad *',
                        isDense: true,
                      ),
                      items: ciudadesBolivia
                          .map(
                              (c) => DropdownMenuItem(value: c, child: Text(c)))
                          .toList(),
                      onChanged: (val) {
                        if (val != null) {
                          setDialogState(() => ciudadElegida = val);
                        }
                      },
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: zonaCtrl,
                      scrollPadding: const EdgeInsets.only(bottom: 140),
                      decoration: const InputDecoration(
                        labelText: 'Zona / Barrio *',
                        isDense: true,
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: calleCtrl,
                      scrollPadding: const EdgeInsets.only(bottom: 140),
                      decoration: const InputDecoration(
                        labelText: 'Calle / Avenida y N° de puerta *',
                        isDense: true,
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: refCtrl,
                      scrollPadding: const EdgeInsets.only(bottom: 140),
                      decoration: const InputDecoration(
                        labelText: 'Referencia (opcional)',
                        isDense: true,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: guardandoDir
                    ? null
                    : () {
                        debounce?.cancel();
                        Navigator.pop(ctx, false);
                      },
                child: const Text('Cancelar'),
              ),
              FilledButton(
                onPressed: guardandoDir
                    ? null
                    : () async {
                        if (zonaCtrl.text.trim().isEmpty ||
                            calleCtrl.text.trim().isEmpty) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content:
                                  Text('Completa Zona y Calle/Avenida.'),
                              backgroundColor: Colors.orange,
                            ),
                          );
                          return;
                        }
                        debounce?.cancel();
                        setDialogState(() => guardandoDir = true);
                        try {
                          final nuevoId = await _servicioPedidos.crearDireccion(
                            ciudad: ciudadElegida,
                            zonaBarrio: zonaCtrl.text,
                            calleNumero: calleCtrl.text,
                            referencia: refCtrl.text,
                          );
                          _direccionSeleccionada = nuevoId;
                          if (ctx.mounted) Navigator.pop(ctx, true);
                        } catch (e) {
                          setDialogState(() => guardandoDir = false);
                          if (!mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text('Error al guardar dirección: $e'),
                              backgroundColor: Colors.red,
                              duration: const Duration(seconds: 6),
                            ),
                          );
                        }
                      },
                child: guardandoDir
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: Colors.white),
                      )
                    : const Text('Guardar'),
              ),
            ],
          );
        },
      ),
    );

    debounce?.cancel();

    if (creada == true) {
      await _cargarDatosIniciales();
    }
  }

  void _ampliarQrDialog(String urlQr) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
        title: const Text(
          'Código QR de Pago — TodoClick',
          style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Image.network(urlQr, width: 250, fit: BoxFit.contain),
            ),
            const SizedBox(height: 12),
            Text(
              'Banco: $_banco\nTitular: $_titular',
              textAlign: TextAlign.center,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ],
        ),
        actions: [
          TextButton.icon(
            onPressed: () => launchUrl(
              Uri.parse(urlQr),
              mode: LaunchMode.externalApplication,
            ),
            icon: const Icon(Icons.download),
            label: const Text('Descargar / Abrir'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Listo'),
          ),
        ],
      ),
    );
  }

  Future<void> _seleccionarComprobante() async {
    final img = await _selectorImagen.pickImage(
      source: ImageSource.gallery,
      imageQuality: 85,
    );
    if (img == null) return;

    final bytes = await img.readAsBytes();
    final esPdf = bytes.length >= 4 &&
        bytes[0] == 0x25 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x44 &&
        bytes[3] == 0x46;

    if (esPdf) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
              'El archivo elegido es un PDF. Por favor sube una captura de imagen (JPG o PNG).'),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    setState(() {
      _archivoComprobante = img;
      _bytesComprobante = bytes;
    });
  }

  Future<void> _finalizarCompra(ProveedorCarrito carrito) async {
    if (carrito.items.isEmpty) return;

    if (_direccionSeleccionada == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Agrega o selecciona una dirección de envío.'),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    if (_metodoPagoId == 1 && _archivoComprobante == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Por favor adjunta el comprobante de tu pago QR.'),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    setState(() => _procesandoCompra = true);
    try {
      final pedidoId = await _servicioPedidos.confirmarPedido(
        direccionId: _direccionSeleccionada!,
        metodoPagoId: _metodoPagoId,
        items: carrito.items,
        comprobanteQr: _archivoComprobante,
      );

      carrito.vaciarCarrito();
      if (!mounted) return;

      await showDialog(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => AlertDialog(
          icon: const Icon(Icons.check_circle, color: Colors.green, size: 56),
          title: const Text('¡Pedido Confirmado!'),
          content: Text(
            'Tu orden #$pedidoId fue registrada con éxito y el stock ya fue reservado.\n\n'
            '${_metodoPagoId == 1 ? 'Validaremos tu comprobante QR a la brevedad.' : 'Prepararemos tu envío para pago contra entrega.'}',
            textAlign: TextAlign.center,
          ),
          actions: [
            FilledButton(
              onPressed: () {
                Navigator.pop(ctx);
                context.go('/catalogo');
              },
              child: const Text('Volver a la tienda'),
            ),
          ],
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('No se pudo procesar el pedido: $e'),
          backgroundColor: Colors.red,
        ),
      );
    } finally {
      if (mounted) setState(() => _procesandoCompra = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final carrito = context.watch<ProveedorCarrito>();
    final bool tieneQrReal = _qrUrl != null && _qrUrl!.isNotEmpty;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Mi Carrito y Pago'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.go('/catalogo'),
        ),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 820),
            child: carrito.items.isEmpty
                ? Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.shopping_cart_outlined,
                            size: 72, color: Colors.grey),
                        const SizedBox(height: 12),
                        const Text(
                          'Tu carrito está vacío',
                          style: TextStyle(fontSize: 18),
                        ),
                        const SizedBox(height: 16),
                        FilledButton(
                          onPressed: () => context.go('/catalogo'),
                          child: const Text('Explorar productos'),
                        ),
                      ],
                    ),
                  )
                : ListView(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 88),
                    children: [
                      // 1. LISTA DE ARTÍCULOS (DISEÑO RESPONSIVO EN 2 FILAS)
                      Text(
                        '1. Resumen de Productos',
                        style: GoogleFonts.poppins(
                            fontSize: 18, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 10),
                      ...carrito.items.map((item) => Card(
                            margin: const EdgeInsets.only(bottom: 10),
                            child: Padding(
                              padding: const EdgeInsets.all(12),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      ClipRRect(
                                        borderRadius: BorderRadius.circular(8),
                                        child: item.urlPortada.isNotEmpty
                                            ? Image.network(item.urlPortada,
                                                width: 64,
                                                height: 64,
                                                fit: BoxFit.cover)
                                            : Container(
                                                width: 64,
                                                height: 64,
                                                color: Colors.grey.shade200,
                                                child: const Icon(Icons.image,
                                                    size: 32),
                                              ),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              item.nombreProducto,
                                              maxLines: 3,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                fontWeight: FontWeight.bold,
                                                fontSize: 15,
                                                height: 1.25,
                                              ),
                                            ),
                                            const SizedBox(height: 4),
                                            Text(
                                              item.descripcionVariante,
                                              style: TextStyle(
                                                fontSize: 12.5,
                                                color: Colors.grey.shade700,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                  const Divider(height: 16),
                                  Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      Text(
                                        'Bs. ${item.precioUnitario.toStringAsFixed(2)} c/u',
                                        style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 14,
                                          color: _azulKlein,
                                        ),
                                      ),
                                      Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          IconButton(
                                            visualDensity:
                                                VisualDensity.compact,
                                            icon: const Icon(
                                                Icons.remove_circle_outline),
                                            onPressed: () =>
                                                carrito.cambiarCantidad(
                                                    item.varianteId, -1),
                                          ),
                                          Padding(
                                            padding: const EdgeInsets.symmetric(
                                                horizontal: 6),
                                            child: Text(
                                              '${item.cantidad}',
                                              style: const TextStyle(
                                                fontWeight: FontWeight.bold,
                                                fontSize: 16,
                                              ),
                                            ),
                                          ),
                                          IconButton(
                                            visualDensity:
                                                VisualDensity.compact,
                                            icon: const Icon(
                                                Icons.add_circle_outline),
                                            onPressed: () =>
                                                carrito.cambiarCantidad(
                                                    item.varianteId, 1),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          )),
                      const Divider(height: 28),

                      // 2. DIRECCIÓN DE ENVÍO (SIN DESBORDES EN MÓVIL)
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              '2. Dirección de Entrega',
                              style: GoogleFonts.poppins(
                                  fontSize: 17, fontWeight: FontWeight.bold),
                            ),
                          ),
                          TextButton.icon(
                            style: TextButton.styleFrom(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 8),
                            ),
                            onPressed: _abrirDialogoNuevaDireccion,
                            icon: const Icon(Icons.add_location_alt, size: 19),
                            label: const Text('Nueva'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      if (_cargandoDatos)
                        const LinearProgressIndicator()
                      else if (_direcciones.isEmpty)
                        OutlinedButton.icon(
                          onPressed: _abrirDialogoNuevaDireccion,
                          icon: const Icon(Icons.add),
                          label: const Text(
                              'Registrar mi primera dirección de envío'),
                        )
                      else
                        DropdownButtonFormField<int>(
                          value: _direccionSeleccionada,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            prefixIcon: Icon(Icons.location_on_outlined),
                          ),
                          items: _direcciones
                              .map((d) => DropdownMenuItem<int>(
                                    value: (d['id'] as num).toInt(),
                                    child: Text(
                                      '${d['ciudad']} - Zona ${d['zona_barrio']}, ${d['calle_numero']}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ))
                              .toList(),
                          onChanged: (v) =>
                              setState(() => _direccionSeleccionada = v),
                        ),
                      const Divider(height: 28),

                      // 3. MÉTODO DE PAGO HÍBRIDO
                      Text(
                        '3. Método de Pago',
                        style: GoogleFonts.poppins(
                            fontSize: 17, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 6),
                      RadioListTile<int>(
                        contentPadding: EdgeInsets.zero,
                        value: 1,
                        groupValue: _metodoPagoId,
                        title: const Text('Transferencia / Pago QR'),
                        subtitle: const Text(
                            'Escanea el QR de TodoClick y sube tu comprobante.'),
                        onChanged: (v) => setState(() => _metodoPagoId = v!),
                      ),
                      if (_metodoPagoId == 1)
                        Container(
                          margin: const EdgeInsets.only(bottom: 12),
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: _azulKlein.withValues(alpha: 0.05),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                                color: _azulKlein.withValues(alpha: 0.2)),
                          ),
                          child: Column(
                            children: [
                              if (tieneQrReal) ...[
                                GestureDetector(
                                  onTap: () => _ampliarQrDialog(_qrUrl!),
                                  child: Container(
                                    padding: const EdgeInsets.all(8),
                                    decoration: BoxDecoration(
                                      color: Colors.white,
                                      borderRadius: BorderRadius.circular(12),
                                      boxShadow: [
                                        BoxShadow(
                                          color: Colors.black
                                              .withValues(alpha: 0.08),
                                          blurRadius: 8,
                                        ),
                                      ],
                                    ),
                                    child: ClipRRect(
                                      borderRadius: BorderRadius.circular(8),
                                      child: Image.network(
                                        _qrUrl!,
                                        width: 165,
                                        height: 165,
                                        fit: BoxFit.contain,
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Wrap(
                                  spacing: 8,
                                  alignment: WrapAlignment.center,
                                  children: [
                                    TextButton.icon(
                                      onPressed: () =>
                                          _ampliarQrDialog(_qrUrl!),
                                      icon:
                                          const Icon(Icons.zoom_in, size: 18),
                                      label: const Text('Ampliar QR'),
                                    ),
                                    TextButton.icon(
                                      onPressed: () => launchUrl(
                                        Uri.parse(_qrUrl!),
                                        mode: LaunchMode.externalApplication,
                                      ),
                                      icon:
                                          const Icon(Icons.download, size: 18),
                                      label: const Text('Descargar QR'),
                                    ),
                                  ],
                                ),
                              ] else
                                const Padding(
                                  padding: EdgeInsets.symmetric(vertical: 8),
                                  child: Icon(Icons.qr_code_2,
                                      size: 110, color: _azulKlein),
                                ),
                              const SizedBox(height: 6),
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                      color:
                                          _azulKlein.withValues(alpha: 0.15)),
                                ),
                                child: Column(
                                  children: [
                                    Text(
                                      'Banco: $_banco',
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 13.5,
                                        color: _azulKlein,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      'Titular: $_titular',
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w600,
                                        fontSize: 13,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 12),
                              FilledButton.tonalIcon(
                                onPressed: _seleccionarComprobante,
                                icon: const Icon(Icons.upload_file),
                                label: Text(_bytesComprobante == null
                                    ? 'Subir captura del comprobante *'
                                    : 'Cambiar comprobante cargado'),
                              ),
                              if (_bytesComprobante != null) ...[
                                const SizedBox(height: 10),
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(8),
                                  child: Image.memory(_bytesComprobante!,
                                      height: 120, fit: BoxFit.cover),
                                ),
                              ],
                            ],
                          ),
                        ),
                      RadioListTile<int>(
                        contentPadding: EdgeInsets.zero,
                        value: 2,
                        groupValue: _metodoPagoId,
                        title: const Text(
                            'Pago Contra Entrega (Efectivo / QR al recibir)'),
                        subtitle: const Text(
                            'Pagas al mensajero cuando recibas tu pedido en domicilio.'),
                        onChanged: (v) => setState(() => _metodoPagoId = v!),
                      ),
                      const Divider(height: 28),

                      // TOTAL Y BOTÓN FINAL
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text('Total a Pagar:',
                              style: TextStyle(
                                  fontSize: 19, fontWeight: FontWeight.bold)),
                          Text(
                            'Bs. ${carrito.totalPagar.toStringAsFixed(2)}',
                            style: GoogleFonts.poppins(
                              fontSize: 23,
                              fontWeight: FontWeight.w900,
                              color: _naranjaPapaya,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          onPressed: _procesandoCompra
                              ? null
                              : () => _finalizarCompra(carrito),
                          style: FilledButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 16),
                          ),
                          icon: _procesandoCompra
                              ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                      strokeWidth: 2, color: Colors.white),
                                )
                              : const Icon(Icons.lock_outline),
                          label: Text(
                            _procesandoCompra
                                ? 'Procesando pedido...'
                                : 'Confirmar Pedido',
                            style: const TextStyle(
                                fontSize: 17, fontWeight: FontWeight.bold),
                          ),
                        ),
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}