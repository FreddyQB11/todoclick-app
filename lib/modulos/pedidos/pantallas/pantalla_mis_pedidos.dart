import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../nucleo/configuracion/configuracion_supabase.dart';
import '../../../nucleo/utilidades/generador_nota_venta_pdf.dart';
import '../../../nucleo/utilidades/servicio_whatsapp.dart';
import '../servicios/servicio_pedidos.dart';

class PantallaMisPedidos extends StatefulWidget {
  const PantallaMisPedidos({super.key});

  @override
  State<PantallaMisPedidos> createState() => _PantallaMisPedidosState();
}

class _PantallaMisPedidosState extends State<PantallaMisPedidos> {
  final _servicio = ServicioPedidos();
  final _buscadorCtrl = TextEditingController();

  late Future<List<FilaPedidoDB>> _futuroPedidos;
  String _nombreClienteActual = '';
  String _textoBusqueda = '';
  int? _estadoFiltroId; // null = Todos

  static const Color _azulKlein = Color(0xFF0033AA);
  static const Color _naranjaPapaya = Color(0xFFFF7711);

  @override
  void initState() {
    super.initState();
    _cargarNombreCliente();
    _recargar();
  }

  @override
  void dispose() {
    _buscadorCtrl.dispose();
    super.dispose();
  }

  Future<void> _cargarNombreCliente() async {
    final uid = ConfiguracionSupabase.cliente.auth.currentUser?.id;
    if (uid == null) return;
    final perfil = await ConfiguracionSupabase.cliente
        .from('perfiles')
        .select('primer_nombre, apellido_paterno')
        .eq('id', uid)
        .maybeSingle();
    if (perfil != null && mounted) {
      setState(() {
        _nombreClienteActual =
            '${perfil['primer_nombre'] ?? ''} ${perfil['apellido_paterno'] ?? ''}'
                .trim();
      });
    }
  }

  void _recargar() {
    setState(() {
      _futuroPedidos = _servicio.obtenerMisPedidos();
    });
  }

  List<FilaPedidoDB> _filtrarPedidos(List<FilaPedidoDB> pedidos) {
    final consulta = _textoBusqueda.trim().toLowerCase();
    final consultaSinNumeral = consulta.replaceAll('#', '');

    return pedidos.where((ped) {
      // 1. Filtro por chip de estado
      if (_estadoFiltroId != null) {
        final int estadoPed = (ped['estado_id'] as num?)?.toInt() ?? 1;
        if (estadoPed != _estadoFiltroId) return false;
      }

      // 2. Filtro por texto (N° orden, producto, marca, fecha o estado)
      if (consulta.isEmpty) return true;

      final ordenId = (ped['id'] ?? '').toString().toLowerCase();
      final fechaTexto =
          _formatearFechaPedido(ped['creado_en']).toLowerCase();
      final estadoNombre =
          (ped['estados_pedido']?['nombre'] ?? '').toString().toLowerCase();
      final metodoPago = (ped['pagos'] is List && (ped['pagos'] as List).isNotEmpty)
          ? ((ped['pagos'] as List).first['metodos_pago']?['nombre'] ?? '')
              .toString()
              .toLowerCase()
          : '';

      if ((consultaSinNumeral.isNotEmpty &&
              ordenId.contains(consultaSinNumeral)) ||
          fechaTexto.contains(consulta) ||
          estadoNombre.contains(consulta) ||
          metodoPago.contains(consulta)) {
        return true;
      }

      final detalles = List<FilaPedidoDB>.from(ped['detalle_pedidos'] ?? []);
      for (final d in detalles) {
        final varProd = d['variantes_producto'];
        final nombreProd =
            (varProd?['productos']?['nombre'] ?? '').toString().toLowerCase();
        final marca = (varProd?['productos']?['marcas']?['nombre'] ?? '')
            .toString()
            .toLowerCase();
        final talla = (varProd?['talla'] ?? '').toString().toLowerCase();
        final color = (varProd?['color'] ?? '').toString().toLowerCase();

        if (nombreProd.contains(consulta) ||
            marca.contains(consulta) ||
            talla.contains(consulta) ||
            color.contains(consulta)) {
          return true;
        }
      }

      return false;
    }).toList();
  }

  Future<void> _verComprobanteQr(int ordenId, String rutaStorage) async {
    try {
      final urlFirmada =
          await _servicio.obtenerUrlComprobantePrivado(rutaStorage);
      if (!mounted) return;
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          title: Row(
            children: [
              const Icon(Icons.qr_code_2, color: _azulKlein),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Comprobante QR • Orden #$ordenId',
                  style: const TextStyle(fontSize: 17),
                ),
              ),
            ],
          ),
          content: SizedBox(
            width: 420,
            child: rutaStorage.toLowerCase().endsWith('.pdf')
                ? SelectableText(
                    'Tu comprobante adjunto es un archivo PDF. Puedes abrirlo o copiar el enlace seguro:\n\n$urlFirmada',
                  )
                : ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: InteractiveViewer(
                      minScale: 0.8,
                      maxScale: 4.0,
                      child: Image.network(
                        urlFirmada,
                        fit: BoxFit.contain,
                        loadingBuilder: (context, child, progress) {
                          if (progress == null) return child;
                          return const SizedBox(
                            height: 220,
                            child: Center(child: CircularProgressIndicator()),
                          );
                        },
                        errorBuilder: (_, __, ___) => const Padding(
                          padding: EdgeInsets.all(20),
                          child: Text(
                            'No se pudo cargar la imagen del comprobante.',
                            textAlign: TextAlign.center,
                          ),
                        ),
                      ),
                    ),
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
        return Colors.grey.shade700;
    }
  }

  String _formatearFechaPedido(dynamic creadoEn) {
    if (creadoEn == null) return '';
    final fecha = DateTime.tryParse(creadoEn.toString())?.toLocal();
    if (fecha == null) return '';
    final dia = fecha.day.toString().padLeft(2, '0');
    final mes = fecha.month.toString().padLeft(2, '0');
    final anio = fecha.year;
    final hora = fecha.hour.toString().padLeft(2, '0');
    final min = fecha.minute.toString().padLeft(2, '0');
    return '$dia/$mes/$anio • $hora:$min';
  }

  String _formatearDetalleItem(dynamic varProd) {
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

  /// Barra visual de progreso por etapas (1: Pendiente -> 2: Pago Verificado -> 3: En Camino -> 4: Entregado)
  Widget _construirLineaTiempoEstado(int estadoId, String estadoNombre) {
    if (estadoId == 5) {
      return Container(
        margin: const EdgeInsets.symmetric(vertical: 10),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: Colors.red.shade50,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.red.shade200),
        ),
        child: Row(
          children: [
            Icon(Icons.cancel_outlined, color: Colors.red.shade700, size: 22),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Este pedido fue cancelado ($estadoNombre). Si tienes dudas, contáctanos por WhatsApp.',
                style: TextStyle(
                  color: Colors.red.shade800,
                  fontWeight: FontWeight.w600,
                  fontSize: 13,
                ),
              ),
            ),
          ],
        ),
      );
    }

    const pasos = [
      {'id': 1, 'titulo': 'Pendiente', 'icono': Icons.receipt_long},
      {'id': 2, 'titulo': 'Verificado', 'icono': Icons.verified_outlined},
      {'id': 3, 'titulo': 'En camino', 'icono': Icons.local_shipping_outlined},
      {'id': 4, 'titulo': 'Entregado', 'icono': Icons.check_circle_outline},
    ];

    final int pasoActual = estadoId.clamp(1, 4);

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 12),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 14),
      decoration: BoxDecoration(
        color: const Color(0xFFF4F7FC),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        children: [
          Row(
            children: List.generate(pasos.length * 2 - 1, (index) {
              if (index.isOdd) {
                final int pasoIzquierdo = (index ~/ 2) + 1;
                final bool lineaActiva = pasoActual > pasoIzquierdo;
                return Expanded(
                  child: Container(
                    height: 3.5,
                    decoration: BoxDecoration(
                      color: lineaActiva
                          ? (pasoActual == 4
                              ? Colors.green.shade600
                              : _azulKlein)
                          : Colors.grey.shade300,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                );
              }

              final int idxPaso = index ~/ 2;
              final paso = pasos[idxPaso];
              final int idPaso = paso['id'] as int;
              final IconData icono = paso['icono'] as IconData;

              final bool completado = pasoActual >= idPaso;
              final bool esActual = pasoActual == idPaso;

              final Color colorActivo =
                  pasoActual == 4 ? Colors.green.shade600 : _azulKlein;

              return Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: completado ? colorActivo : Colors.white,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: completado
                        ? (esActual && pasoActual < 4
                            ? _naranjaPapaya
                            : colorActivo)
                        : Colors.grey.shade400,
                    width: esActual ? 2.5 : 1.5,
                  ),
                  boxShadow: esActual
                      ? [
                          BoxShadow(
                            color: colorActivo.withValues(alpha: 0.25),
                            blurRadius: 6,
                            offset: const Offset(0, 2),
                          ),
                        ]
                      : null,
                ),
                child: Icon(
                  completado && pasoActual > idPaso ? Icons.check : icono,
                  size: 18,
                  color: completado ? Colors.white : Colors.grey.shade500,
                ),
              );
            }),
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: pasos.map((paso) {
              final int idPaso = paso['id'] as int;
              final String titulo = paso['titulo'] as String;
              final bool activo = pasoActual >= idPaso;
              final bool esActual = pasoActual == idPaso;

              return SizedBox(
                width: 68,
                child: Text(
                  titulo,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: esActual ? FontWeight.w800 : FontWeight.w600,
                    color: activo
                        ? (pasoActual == 4
                            ? Colors.green.shade800
                            : _azulKlein)
                        : Colors.grey.shade600,
                  ),
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  Widget _construirBuscadorYFiltros(
    List<FilaPedidoDB> todosLosPedidos,
    int totalFiltrados,
  ) {
    final bool hayFiltroActivo =
        _textoBusqueda.trim().isNotEmpty || _estadoFiltroId != null;

    int contarEstado(int? id) {
      if (id == null) return todosLosPedidos.length;
      return todosLosPedidos
          .where((p) => ((p['estado_id'] as num?)?.toInt() ?? 1) == id)
          .length;
    }

    final opcionesEstado = <({int? id, String etiqueta, Color color})>[
      (id: null, etiqueta: 'Todos (${contarEstado(null)})', color: _azulKlein),
      (
        id: 1,
        etiqueta: 'Pendiente (${contarEstado(1)})',
        color: _naranjaPapaya
      ),
      (
        id: 2,
        etiqueta: 'Verificado (${contarEstado(2)})',
        color: Colors.blue.shade700
      ),
      (id: 3, etiqueta: 'En camino (${contarEstado(3)})', color: _azulKlein),
      (
        id: 4,
        etiqueta: 'Entregado (${contarEstado(4)})',
        color: Colors.green.shade700
      ),
    ];

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _buscadorCtrl,
                  onChanged: (valor) => setState(() => _textoBusqueda = valor),
                  textInputAction: TextInputAction.search,
                  decoration: InputDecoration(
                    hintText: 'Buscar por # orden, producto, marca o fecha...',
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
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 11),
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
                      borderSide:
                          const BorderSide(color: _azulKlein, width: 1.8),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filledTonal(
                onPressed: _recargar,
                tooltip: 'Actualizar pedidos',
                icon: const Icon(Icons.refresh, color: _azulKlein),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 38,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: opcionesEstado.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (context, idx) {
                final op = opcionesEstado[idx];
                final bool activo = _estadoFiltroId == op.id;
                return ChoiceChip(
                  label: Text(
                    op.etiqueta,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: activo ? Colors.white : Colors.black87,
                    ),
                  ),
                  selected: activo,
                  selectedColor: op.color,
                  backgroundColor: Colors.white,
                  checkmarkColor: Colors.white,
                  side: BorderSide(
                    color:
                        activo ? op.color : op.color.withValues(alpha: 0.35),
                  ),
                  onSelected: (_) {
                    setState(() {
                      _estadoFiltroId = activo ? null : op.id;
                    });
                  },
                );
              },
            ),
          ),
          if (hayFiltroActivo)
            Padding(
              padding: const EdgeInsets.only(top: 6, left: 4, right: 4),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Mostrando $totalFiltrados de ${todosLosPedidos.length} pedidos',
                    style: TextStyle(
                      fontSize: 12,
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
                        fontSize: 12,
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

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 820),
        child: FutureBuilder<List<FilaPedidoDB>>(
          future: _futuroPedidos,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snapshot.hasError) {
              return Center(
                  child: Text('Error al cargar pedidos: ${snapshot.error}'));
            }

            final todosLosPedidos = snapshot.data ?? [];
            if (todosLosPedidos.isEmpty) {
              return Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.receipt_long_outlined,
                        size: 68, color: Colors.grey),
                    const SizedBox(height: 12),
                    const Text('Aún no realizaste ningún pedido.'),
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: () => context.go('/catalogo'),
                      child: const Text('Ir a comprar'),
                    ),
                  ],
                ),
              );
            }

            final pedidos = _filtrarPedidos(todosLosPedidos);

            return Column(
              children: [
                _construirBuscadorYFiltros(todosLosPedidos, pedidos.length),
                Expanded(
                  child: pedidos.isEmpty
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.search_off_rounded,
                                    size: 56, color: Colors.grey.shade400),
                                const SizedBox(height: 10),
                                Text(
                                  'No se encontraron pedidos con esa búsqueda.',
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
                                  label: const Text('Ver todos mis pedidos'),
                                ),
                              ],
                            ),
                          ),
                        )
                      : RefreshIndicator(
                          onRefresh: () async => _recargar(),
                          child: ListView.separated(
                            padding: const EdgeInsets.fromLTRB(16, 10, 16, 84),
                            itemCount: pedidos.length,
                            separatorBuilder: (_, __) =>
                                const SizedBox(height: 14),
                            itemBuilder: (context, idx) {
                              final ped = pedidos[idx];
                              final int ordenId = (ped['id'] as num).toInt();
                              final double totalOrden =
                                  (ped['total'] as num?)?.toDouble() ?? 0.0;
                              final int estadoId =
                                  (ped['estado_id'] as num?)?.toInt() ?? 1;
                              final String estadoNombre =
                                  ped['estados_pedido']?['nombre']
                                          ?.toString() ??
                                      'Pendiente';
                              final String fechaTexto =
                                  _formatearFechaPedido(ped['creado_en']);
                              final dir = ped['direcciones'];
                              final detalles = List<FilaPedidoDB>.from(
                                  ped['detalle_pedidos'] ?? []);
                              final pagos = List<FilaPedidoDB>.from(
                                  ped['pagos'] ?? []);
                              final pago =
                                  pagos.isNotEmpty ? pagos.first : null;
                              final metodoPago = pago != null
                                  ? (pago['metodos_pago']?['nombre'] ?? '')
                                  : '';
                              final String? rutaComprobante =
                                  pago?['comprobante_url']?.toString();

                              return Card(
                                elevation: 2,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(16),
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.all(16),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.spaceBetween,
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                'Orden #$ordenId',
                                                style: GoogleFonts.poppins(
                                                  fontSize: 18,
                                                  fontWeight: FontWeight.w800,
                                                  color: _azulKlein,
                                                ),
                                              ),
                                              if (fechaTexto.isNotEmpty)
                                                Text(
                                                  fechaTexto,
                                                  style: TextStyle(
                                                    fontSize: 12,
                                                    color: Colors.grey.shade600,
                                                  ),
                                                ),
                                            ],
                                          ),
                                          Chip(
                                            label: Text(
                                              estadoNombre,
                                              style: const TextStyle(
                                                color: Colors.white,
                                                fontWeight: FontWeight.bold,
                                              ),
                                            ),
                                            backgroundColor:
                                                _colorEstado(estadoId),
                                          ),
                                        ],
                                      ),

                                      // Seguimiento visual por etapas
                                      _construirLineaTiempoEstado(
                                          estadoId, estadoNombre),

                                      if (dir != null)
                                        Text(
                                          'Entrega: ${dir['ciudad']} - Zona ${dir['zona_barrio']}, ${dir['calle_numero']}',
                                          style: TextStyle(
                                              color: Colors.grey.shade700),
                                        ),
                                      if (metodoPago.isNotEmpty)
                                        Text(
                                          'Método de pago: $metodoPago',
                                          style: TextStyle(
                                              color: Colors.grey.shade700),
                                        ),
                                      const Divider(height: 20),
                                      ...detalles.map((d) {
                                        final varProd = d['variantes_producto'];
                                        final nombreProd =
                                            varProd?['productos']?['nombre'] ??
                                                'Artículo';
                                        final extra =
                                            _formatearDetalleItem(varProd);
                                        return Padding(
                                          padding:
                                              const EdgeInsets.only(bottom: 4),
                                          child: Row(
                                            mainAxisAlignment:
                                                MainAxisAlignment.spaceBetween,
                                            children: [
                                              Expanded(
                                                  child: Text(
                                                      '${d['cantidad']}x $nombreProd$extra')),
                                              Text(
                                                  'Bs. ${((d['cantidad'] as num) * (d['precio_unitario'] as num)).toStringAsFixed(2)}'),
                                            ],
                                          ),
                                        );
                                      }),
                                      const Divider(height: 20),
                                      Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.spaceBetween,
                                        children: [
                                          const Text('Total pagado:',
                                              style: TextStyle(
                                                  fontWeight: FontWeight.bold)),
                                          Text(
                                            'Bs. ${totalOrden.toStringAsFixed(2)}',
                                            style: GoogleFonts.poppins(
                                              fontSize: 18,
                                              fontWeight: FontWeight.w900,
                                              color: _naranjaPapaya,
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 14),
                                      Center(
                                        child: ConstrainedBox(
                                          constraints: const BoxConstraints(
                                              maxWidth: 320),
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.stretch,
                                            children: [
                                              if (rutaComprobante != null &&
                                                  rutaComprobante
                                                      .isNotEmpty) ...[
                                                FilledButton.tonalIcon(
                                                  onPressed: () =>
                                                      _verComprobanteQr(ordenId,
                                                          rutaComprobante),
                                                  style:
                                                      FilledButton.styleFrom(
                                                    backgroundColor: _azulKlein
                                                        .withValues(
                                                            alpha: 0.12),
                                                    foregroundColor: _azulKlein,
                                                    minimumSize: const Size(
                                                        double.infinity, 42),
                                                    shape:
                                                        RoundedRectangleBorder(
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                              12),
                                                    ),
                                                  ),
                                                  icon: const Icon(
                                                      Icons.receipt_outlined,
                                                      size: 18),
                                                  label: const Text(
                                                    'Ver Comprobante',
                                                    style: TextStyle(
                                                        fontWeight:
                                                            FontWeight.w700),
                                                  ),
                                                ),
                                                const SizedBox(height: 8),
                                              ],
                                              OutlinedButton.icon(
                                                onPressed: () =>
                                                    ServicioWhatsapp
                                                        .consultarPedidoCliente(
                                                  context: context,
                                                  ordenId: ordenId,
                                                  total: totalOrden,
                                                  estadoNombre: estadoNombre,
                                                  nombreCliente:
                                                      _nombreClienteActual
                                                              .isEmpty
                                                          ? 'Cliente'
                                                          : _nombreClienteActual,
                                                  detalles: detalles,
                                                ),
                                                style: OutlinedButton.styleFrom(
                                                  foregroundColor:
                                                      Colors.green.shade700,
                                                  side: BorderSide(
                                                      color: Colors
                                                          .green.shade700),
                                                  minimumSize: const Size(
                                                      double.infinity, 42),
                                                  shape: RoundedRectangleBorder(
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            12),
                                                  ),
                                                ),
                                                icon: const Icon(Icons.chat,
                                                    size: 18),
                                                label: const Text(
                                                  'Consulta WhatsApp',
                                                  style: TextStyle(
                                                      fontWeight:
                                                          FontWeight.w700),
                                                ),
                                              ),
                                              const SizedBox(height: 8),
                                              OutlinedButton.icon(
                                                onPressed: () async {
                                                  await GeneradorNotaVentaPdf
                                                      .generarYMostrarNotaVenta(
                                                    pedido: ped,
                                                    nombreClienteExplicito:
                                                        _nombreClienteActual,
                                                  );
                                                  if (!context.mounted) return;
                                                  ScaffoldMessenger.of(context)
                                                      .showSnackBar(
                                                    SnackBar(
                                                      content: Text(
                                                          'Nota de Venta Orden #$ordenId descargada en PDF.'),
                                                      backgroundColor:
                                                          _azulKlein,
                                                    ),
                                                  );
                                                },
                                                style: OutlinedButton.styleFrom(
                                                  foregroundColor: _azulKlein,
                                                  side: const BorderSide(
                                                      color: _azulKlein),
                                                  minimumSize: const Size(
                                                      double.infinity, 42),
                                                  shape: RoundedRectangleBorder(
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            12),
                                                  ),
                                                ),
                                                icon: const Icon(
                                                    Icons.download_rounded,
                                                    color: Colors.red,
                                                    size: 19),
                                                label: const Text(
                                                  'Nota de Venta PDF',
                                                  style: TextStyle(
                                                      fontWeight:
                                                          FontWeight.w700),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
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
            );
          },
        ),
      ),
    );
  }
}