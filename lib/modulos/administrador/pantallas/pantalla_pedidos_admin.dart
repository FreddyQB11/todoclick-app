import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../nucleo/utilidades/generador_nota_venta_pdf.dart';
import '../../../nucleo/utilidades/servicio_whatsapp.dart';
import '../../pedidos/servicios/servicio_pedidos.dart';

class PantallaPedidosAdmin extends StatefulWidget {
  final bool incrustadoEnPanel;

  const PantallaPedidosAdmin({
    super.key,
    this.incrustadoEnPanel = false,
  });

  @override
  State<PantallaPedidosAdmin> createState() => _PantallaPedidosAdminState();
}

class _PantallaPedidosAdminState extends State<PantallaPedidosAdmin> {
  final _servicio = ServicioPedidos();
  final _buscadorCtrl = TextEditingController();
  List<FilaPedidoDB> _pedidos = [];
  List<FilaPedidoDB> _estados = [];
  int? _estadoFiltroId; // null = Todos
  String _textoBusqueda = '';
  bool _cargando = true;

  static const Color _azulKlein = Color(0xFF0033AA);
  static const Color _naranjaPapaya = Color(0xFFFF7711);

  @override
  void initState() {
    super.initState();
    _cargarTodo();
  }

  @override
  void dispose() {
    _buscadorCtrl.dispose();
    super.dispose();
  }

  Future<void> _cargarTodo() async {
    setState(() => _cargando = true);
    try {
      final peds = await _servicio.listarTodosLosPedidosAdmin();
      final ests = await _servicio.obtenerEstadosPedido();
      if (!mounted) return;
      setState(() {
        _pedidos = peds;
        _estados = ests;
        _cargando = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _cargando = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error cargando órdenes: $e')),
      );
    }
  }

  int _contarPorEstado(int? estadoId) {
    if (estadoId == null) return _pedidos.length;
    return _pedidos
        .where((ped) => (ped['estado_id'] as num?)?.toInt() == estadoId)
        .length;
  }

  Color _colorEstado(int estadoId) {
    switch (estadoId) {
      case 1:
        return _naranjaPapaya;
      case 2:
        return Colors.blue.shade700;
      case 3:
        return _azulKlein;
      case 4:
        return Colors.green.shade700;
      case 5:
        return Colors.red.shade700;
      default:
        return _azulKlein;
    }
  }

  List<FilaPedidoDB> get _pedidosFiltrados {
    final consulta = _textoBusqueda.trim().toLowerCase();
    final consultaSinNumeral = consulta.replaceAll('#', '');

    return _pedidos.where((ped) {
      // 1. Filtro por Chip de Estado
      if (_estadoFiltroId != null) {
        final int estadoPed = (ped['estado_id'] as num?)?.toInt() ?? -1;
        if (estadoPed != _estadoFiltroId) return false;
      }

      // 2. Filtro por texto (Cliente, Celular o N° de Orden)
      if (consulta.isEmpty) return true;

      final perfil = ped['perfiles'];
      final nombreCompleto = perfil != null
          ? '${perfil['primer_nombre'] ?? ''} ${perfil['apellido_paterno'] ?? ''}'
              .trim()
              .toLowerCase()
          : '';
      final telefono =
          (perfil?['telefono'] ?? '').toString().trim().toLowerCase();
      final telefonoSoloDigitos = telefono.replaceAll(RegExp(r'[^0-9]'), '');
      final ordenId = (ped['id'] ?? '').toString().toLowerCase();

      return nombreCompleto.contains(consulta) ||
          telefono.contains(consulta) ||
          (consultaSinNumeral.isNotEmpty &&
              telefonoSoloDigitos.contains(consultaSinNumeral)) ||
          (consultaSinNumeral.isNotEmpty &&
              ordenId.contains(consultaSinNumeral));
    }).toList();
  }

  Future<void> _verComprobanteQr(String rutaStorage) async {
    try {
      final urlFirmada =
          await _servicio.obtenerUrlComprobantePrivado(rutaStorage);
      if (!mounted) return;
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Comprobante de Pago QR'),
          content: SizedBox(
            width: 420,
            child: rutaStorage.toLowerCase().endsWith('.pdf')
                ? SelectableText(
                    'El comprobante es un PDF. Ábrelo en tu navegador:\n\n$urlFirmada')
                : ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Image.network(urlFirmada, fit: BoxFit.contain),
                  ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cerrar'),
            ),
          ],
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('No se pudo abrir el comprobante: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  Future<void> _cambiarEstado(int pedidoId, int nuevoEstadoId) async {
    try {
      await _servicio.actualizarEstadoPedido(
        pedidoId: pedidoId,
        nuevoEstadoId: nuevoEstadoId,
      );
      await _cargarTodo();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Estado de la Orden #$pedidoId actualizado'),
          backgroundColor: Colors.green,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error al actualizar estado: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  String _formatearVarianteDetalle(dynamic varProd) {
    if (varProd == null) return '';
    final marca =
        (varProd['productos']?['marcas']?['nombre'] ?? '').toString().trim();
    final talla = (varProd['talla'] ?? '').toString().trim();
    final color = (varProd['color'] ?? '').toString().trim();
    final partes = <String>[];
    if (marca.isNotEmpty) partes.add('Marca: $marca');
    if (talla.isNotEmpty) partes.add('Talla: $talla');
    if (color.isNotEmpty) partes.add('Color: $color');
    return partes.isEmpty ? '' : ' (${partes.join(' | ')})';
  }

  Widget _construirFiltrosRapidosEstado() {
    return SizedBox(
      height: 50,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 2),
        children: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ChoiceChip(
              label: Text(
                'Todos (${_contarPorEstado(null)})',
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 12.5,
                  color: _estadoFiltroId == null ? Colors.white : _azulKlein,
                ),
              ),
              selected: _estadoFiltroId == null,
              selectedColor: _azulKlein,
              backgroundColor: Colors.white,
              checkmarkColor: Colors.white,
              onSelected: (_) => setState(() => _estadoFiltroId = null),
            ),
          ),
          ..._estados.map((est) {
            final int idEst = (est['id'] as num).toInt();
            final String nombreEst = est['nombre'].toString();
            final int cantidad = _contarPorEstado(idEst);
            final bool seleccionado = _estadoFiltroId == idEst;
            final Color colorChip = _colorEstado(idEst);

            return Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ChoiceChip(
                label: Text(
                  '$nombreEst ($cantidad)',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 12.5,
                    color: seleccionado ? Colors.white : Colors.black87,
                  ),
                ),
                selected: seleccionado,
                selectedColor: colorChip,
                backgroundColor: Colors.white,
                checkmarkColor: Colors.white,
                side: BorderSide(
                  color: seleccionado
                      ? colorChip
                      : colorChip.withValues(alpha: 0.4),
                ),
                onSelected: (_) => setState(() {
                  _estadoFiltroId = seleccionado ? null : idEst;
                }),
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _construirBarraBuscador(int totalFiltrados) {
    final bool hayFiltroActivo =
        _textoBusqueda.trim().isNotEmpty || _estadoFiltroId != null;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: _buscadorCtrl,
            onChanged: (valor) => setState(() => _textoBusqueda = valor),
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              hintText: 'Buscar por cliente, N° de celular o # orden...',
              prefixIcon: const Icon(Icons.search, color: _azulKlein),
              suffixIcon: _textoBusqueda.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.close),
                      tooltip: 'Limpiar búsqueda',
                      onPressed: () {
                        _buscadorCtrl.clear();
                        setState(() => _textoBusqueda = '');
                      },
                    )
                  : null,
              filled: true,
              fillColor: Colors.white,
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(color: Colors.grey.shade300),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(color: Colors.grey.shade300),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: _azulKlein, width: 1.8),
              ),
            ),
          ),
          if (hayFiltroActivo)
            Padding(
              padding: const EdgeInsets.only(top: 6, left: 4),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Mostrando $totalFiltrados de ${_pedidos.length} pedidos',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: Colors.grey.shade700,
                    ),
                  ),
                  GestureDetector(
                    onTap: () {
                      _buscadorCtrl.clear();
                      setState(() {
                        _textoBusqueda = '';
                        _estadoFiltroId = null;
                      });
                    },
                    child: const Text(
                      'Limpiar filtros',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.bold,
                        color: _azulKlein,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _construirContenido() {
    final filtrados = _pedidosFiltrados;

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 880),
        child: _cargando
            ? const Center(child: CircularProgressIndicator())
            : _pedidos.isEmpty
                ? const Center(child: Text('Aún no hay pedidos registrados.'))
                : Column(
                    children: [
                      _construirFiltrosRapidosEstado(),
                      _construirBarraBuscador(filtrados.length),
                      Expanded(
                        child: filtrados.isEmpty
                            ? Center(
                                child: Padding(
                                  padding: const EdgeInsets.all(24),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(Icons.filter_list_off,
                                          size: 56,
                                          color: Colors.grey.shade400),
                                      const SizedBox(height: 10),
                                      Text(
                                        'No hay pedidos que coincidan con el filtro seleccionado.',
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                          fontSize: 15,
                                          color: Colors.grey.shade700,
                                        ),
                                      ),
                                      const SizedBox(height: 12),
                                      OutlinedButton.icon(
                                        onPressed: () {
                                          _buscadorCtrl.clear();
                                          setState(() {
                                            _textoBusqueda = '';
                                            _estadoFiltroId = null;
                                          });
                                        },
                                        icon: const Icon(Icons.clear_all),
                                        label: const Text('Mostrar todos'),
                                      ),
                                    ],
                                  ),
                                ),
                              )
                            : RefreshIndicator(
                                onRefresh: _cargarTodo,
                                child: ListView.separated(
                                  padding:
                                      const EdgeInsets.fromLTRB(16, 8, 16, 84),
                                  itemCount: filtrados.length,
                                  separatorBuilder: (_, __) =>
                                      const SizedBox(height: 12),
                                  itemBuilder: (context, idx) {
                                    final ped = filtrados[idx];
                                    final int pedidoId =
                                        (ped['id'] as num).toInt();
                                    final double totalOrden =
                                        (ped['total'] as num?)?.toDouble() ??
                                            0.0;
                                    final int estadoActual =
                                        (ped['estado_id'] as num).toInt();
                                    final String estadoNombre =
                                        ped['estados_pedido']?['nombre']
                                                ?.toString() ??
                                            'Pendiente';

                                    final perfil = ped['perfiles'];
                                    final String soloNombreCliente = perfil !=
                                            null
                                        ? '${perfil['primer_nombre'] ?? ''} ${perfil['apellido_paterno'] ?? ''}'
                                            .trim()
                                        : 'Cliente';
                                    final String telefonoCliente =
                                        perfil?['telefono']?.toString() ?? '';
                                    final String etiquetaCliente =
                                        telefonoCliente.isNotEmpty
                                            ? '$soloNombreCliente ($telefonoCliente)'
                                            : soloNombreCliente;

                                    final dir = ped['direcciones'];
                                    final detalles = List<FilaPedidoDB>.from(
                                        ped['detalle_pedidos'] ?? []);
                                    final pagos = List<FilaPedidoDB>.from(
                                        ped['pagos'] ?? []);
                                    final pago =
                                        pagos.isNotEmpty ? pagos.first : null;
                                    final String? rutaComprobante =
                                        pago?['comprobante_url']?.toString();

                                    return Card(
                                      child: Padding(
                                        padding: const EdgeInsets.all(16),
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Row(
                                              mainAxisAlignment:
                                                  MainAxisAlignment
                                                      .spaceBetween,
                                              children: [
                                                Expanded(
                                                  child: Text(
                                                    'Orden #$pedidoId — Bs.${totalOrden.toStringAsFixed(2)}',
                                                    style: GoogleFonts.poppins(
                                                      fontSize: 17,
                                                      fontWeight:
                                                          FontWeight.w800,
                                                      color: _azulKlein,
                                                    ),
                                                  ),
                                                ),
                                                if (_estados.isNotEmpty)
                                                  DropdownButton<int>(
                                                    value: estadoActual,
                                                    items: _estados
                                                        .map((e) =>
                                                            DropdownMenuItem<
                                                                int>(
                                                              value: (e['id']
                                                                      as num)
                                                                  .toInt(),
                                                              child: Text(
                                                                  e['nombre']
                                                                      .toString()),
                                                            ))
                                                        .toList(),
                                                    onChanged: (nuevo) {
                                                      if (nuevo != null &&
                                                          nuevo !=
                                                              estadoActual) {
                                                        _cambiarEstado(
                                                            pedidoId, nuevo);
                                                      }
                                                    },
                                                  ),
                                              ],
                                            ),
                                            const SizedBox(height: 4),
                                            Text('Cliente: $etiquetaCliente',
                                                style: const TextStyle(
                                                    fontWeight:
                                                        FontWeight.w600)),
                                            if (dir != null)
                                              Text(
                                                'Dirección: ${dir['ciudad']} - Zona ${dir['zona_barrio']}, ${dir['calle_numero']} ${dir['referencia'] != null && dir['referencia'].toString().isNotEmpty ? '(${dir['referencia']})' : ''}',
                                              ),
                                            const Divider(height: 20),
                                            ...detalles.map((d) {
                                              final varProd =
                                                  d['variantes_producto'];
                                              final prodNombre =
                                                  varProd?['productos']
                                                          ?['nombre'] ??
                                                      'Producto';
                                              final detalleVariante =
                                                  _formatearVarianteDetalle(
                                                      varProd);
                                              return Padding(
                                                padding: const EdgeInsets.only(
                                                    bottom: 4),
                                                child: Text(
                                                  '• ${d['cantidad']}x $prodNombre$detalleVariante — Bs.${d['precio_unitario']} c/u',
                                                  style: const TextStyle(
                                                      fontWeight:
                                                          FontWeight.w500),
                                                ),
                                              );
                                            }),
                                            const SizedBox(height: 12),
                                            Wrap(
                                              alignment:
                                                  WrapAlignment.spaceBetween,
                                              crossAxisAlignment:
                                                  WrapCrossAlignment.center,
                                              spacing: 8,
                                              runSpacing: 8,
                                              children: [
                                                Text(
                                                  'Pago: ${pago?['metodos_pago']?['nombre'] ?? 'N/A'}',
                                                  style: const TextStyle(
                                                      fontWeight:
                                                          FontWeight.bold,
                                                      color: _naranjaPapaya),
                                                ),
                                                Wrap(
                                                  spacing: 8,
                                                  runSpacing: 8,
                                                  children: [
                                                    if (telefonoCliente
                                                        .isNotEmpty)
                                                      OutlinedButton.icon(
                                                        onPressed: () =>
                                                            ServicioWhatsapp
                                                                .notificarEstadoAlCliente(
                                                          context: context,
                                                          telefonoCliente:
                                                              telefonoCliente,
                                                          nombreCliente:
                                                              soloNombreCliente,
                                                          ordenId: pedidoId,
                                                          total: totalOrden,
                                                          estadoNombre:
                                                              estadoNombre,
                                                          detalles: detalles,
                                                        ),
                                                        style: OutlinedButton
                                                            .styleFrom(
                                                          foregroundColor:
                                                              Colors.green
                                                                  .shade700,
                                                          side: BorderSide(
                                                              color: Colors
                                                                  .green
                                                                  .shade700),
                                                        ),
                                                        icon: const Icon(
                                                            Icons.chat,
                                                            size: 18),
                                                        label: const Text(
                                                            'Notificar WhatsApp'),
                                                      ),
                                                    OutlinedButton.icon(
                                                      onPressed: () =>
                                                          GeneradorNotaVentaPdf
                                                              .generarYMostrarNotaVenta(
                                                        pedido: ped,
                                                      ),
                                                      icon: const Icon(
                                                          Icons.picture_as_pdf,
                                                          color: Colors.red,
                                                          size: 18),
                                                      label: const Text(
                                                          'Nota Venta PDF'),
                                                    ),
                                                    if (rutaComprobante !=
                                                            null &&
                                                        rutaComprobante
                                                            .isNotEmpty)
                                                      FilledButton.tonalIcon(
                                                        onPressed: () =>
                                                            _verComprobanteQr(
                                                                rutaComprobante),
                                                        icon: const Icon(
                                                            Icons.receipt,
                                                            size: 18),
                                                        label: const Text(
                                                            'Comprobante QR'),
                                                      ),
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
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.incrustadoEnPanel) {
      return _construirContenido();
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Gestión de Pedidos y Pagos'),
        backgroundColor: _azulKlein,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _cargarTodo,
            tooltip: 'Actualizar pedidos',
          ),
        ],
      ),
      body: _construirContenido(),
    );
  }
}