import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../nucleo/utilidades/exportador_csv.dart';
import '../../pedidos/servicios/servicio_pedidos.dart';
import '../servicios/servicio_admin_productos.dart';

enum _FiltroPeriodo { todo, hoy, semana, mes, trimestre, personalizado }

class _ResumenMetodoPago {
  final String nombre;
  int cantidadPedidos = 0;
  double montoTotal = 0.0;

  _ResumenMetodoPago(this.nombre);
}

class _ResumenProductoVendido {
  final String nombreProducto;
  final String marca;
  final String variante;
  int unidadesVendidas = 0;
  double ingresosGenerados = 0.0;

  _ResumenProductoVendido({
    required this.nombreProducto,
    required this.marca,
    required this.variante,
  });
}

class PantallaDashboardAdmin extends StatefulWidget {
  final bool incrustadoEnPanel;
  final Listenable? refrescarNotifier;

  const PantallaDashboardAdmin({
    super.key,
    this.incrustadoEnPanel = false,
    this.refrescarNotifier,
  });

  @override
  State<PantallaDashboardAdmin> createState() => _PantallaDashboardAdminState();
}

class _PantallaDashboardAdminState extends State<PantallaDashboardAdmin> {
  final _servicioPedidos = ServicioPedidos();
  final _servicioProductos = ServicioAdminProductos();

  static const Color _azulKlein = Color(0xFF0033AA);
  static const Color _naranjaPapaya = Color(0xFFFF7711);

  bool _cargando = true;
  bool _exportando = false;

  List<FilaPedidoDB> _todosLosPedidos = [];
  List<FilaPedidoDB> _pedidosFiltrados = [];
  List<FilaDB> _estadosCatalogo = [];
  List<FilaDB> _alertasStock = [];

  _FiltroPeriodo _periodoSeleccionado = _FiltroPeriodo.todo;
  DateTime? _fechaInicio;
  DateTime? _fechaFin;

  double _ingresosTotales = 0.0;
  double _ingresosConfirmados = 0.0;
  int _pedidosValidosCount = 0;
  int _pedidosCanceladosCount = 0;
  final Map<String, int> _conteoPorEstado = {};
  final Map<String, _ResumenMetodoPago> _resumenMetodosPago = {};
  List<_ResumenProductoVendido> _productosMasVendidos = [];

  @override
  void initState() {
    super.initState();
    widget.refrescarNotifier?.addListener(_onRefrescarExterno);
    _cargarMetricas();
  }

  @override
  void didUpdateWidget(covariant PantallaDashboardAdmin oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.refrescarNotifier != widget.refrescarNotifier) {
      oldWidget.refrescarNotifier?.removeListener(_onRefrescarExterno);
      widget.refrescarNotifier?.addListener(_onRefrescarExterno);
    }
  }

  @override
  void dispose() {
    widget.refrescarNotifier?.removeListener(_onRefrescarExterno);
    super.dispose();
  }

  void _onRefrescarExterno() {
    if (mounted) {
      _cargarMetricas(silencioso: true);
    }
  }

  Future<void> _cargarMetricas({bool silencioso = false}) async {
    if (!silencioso) {
      setState(() => _cargando = true);
    }
    try {
      final pedidos = await _servicioPedidos.listarTodosLosPedidosAdmin();
      final estados = await _servicioPedidos.obtenerEstadosPedido();
      final productos = await _servicioProductos.listarProductosConDetalle();

      final List<FilaDB> bajoStock = [];
      for (final prod in productos) {
        if (prod['activo'] != true) continue;
        final vars = List<FilaDB>.from(prod['variantes_producto'] ?? []);
        for (final v in vars) {
          final int stock = (v['stock'] as num?)?.toInt() ?? 0;
          if (stock <= 3) {
            final talla = v['talla']?.toString() ?? '';
            final color = v['color']?.toString() ?? '';
            final varianteDesc = (talla.isEmpty && color.isEmpty)
                ? 'Estándar'
                : '$talla $color'.trim();

            bajoStock.add({
              'producto': prod['nombre'].toString(),
              'categoria': prod['categorias']?['nombre'] ?? '',
              'variante': varianteDesc,
              'stock': stock,
            });
          }
        }
      }

      bajoStock.sort((a, b) => (a['stock'] as int).compareTo(b['stock'] as int));

      if (!mounted) return;
      _todosLosPedidos = pedidos;
      _estadosCatalogo = estados;
      _alertasStock = bajoStock;
      _aplicarFiltroPeriodo(_periodoSeleccionado, actualizarState: false);

      setState(() {
        _cargando = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _cargando = false);
      if (!silencioso) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error al calcular métricas: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  DateTime? _parsearFechaPedido(dynamic valor) {
    if (valor == null) return null;
    final parsed = DateTime.tryParse(valor.toString());
    return parsed?.toLocal();
  }

  String _normalizarNombreMetodoPago(FilaPedidoDB ped) {
    final pagos = List<FilaPedidoDB>.from(ped['pagos'] ?? []);
    if (pagos.isEmpty) return 'Otro';
    final int? metodoId = (pagos.first['metodo_pago_id'] as num?)?.toInt();
    final String rawNombre =
        (pagos.first['metodos_pago']?['nombre'] ?? '').toString().trim();

    if (metodoId == 1 || rawNombre.toLowerCase().contains('qr')) {
      return 'Pago QR';
    }
    if (metodoId == 2 ||
        rawNombre.toLowerCase().contains('contra') ||
        rawNombre.toLowerCase().contains('entrega')) {
      return 'Contra Entrega';
    }
    return rawNombre.isEmpty ? 'Otro' : rawNombre;
  }

  void _aplicarFiltroPeriodo(
    _FiltroPeriodo nuevoPeriodo, {
    DateTime? inicioCustom,
    DateTime? finCustom,
    bool actualizarState = true,
  }) {
    final ahora = DateTime.now();
    final hoyInicio = DateTime(ahora.year, ahora.month, ahora.day);
    final hoyFin = DateTime(ahora.year, ahora.month, ahora.day, 23, 59, 59);

    DateTime? desde;
    DateTime? hasta;

    switch (nuevoPeriodo) {
      case _FiltroPeriodo.hoy:
        desde = hoyInicio;
        hasta = hoyFin;
        break;
      case _FiltroPeriodo.semana:
        desde = hoyInicio.subtract(const Duration(days: 6));
        hasta = hoyFin;
        break;
      case _FiltroPeriodo.mes:
        desde = DateTime(ahora.year, ahora.month, 1);
        hasta = hoyFin;
        break;
      case _FiltroPeriodo.trimestre:
        desde = hoyInicio.subtract(const Duration(days: 89));
        hasta = hoyFin;
        break;
      case _FiltroPeriodo.personalizado:
        final ini = inicioCustom ?? _fechaInicio ?? hoyInicio;
        final fin = finCustom ?? _fechaFin ?? hoyFin;
        desde = DateTime(ini.year, ini.month, ini.day);
        hasta = DateTime(fin.year, fin.month, fin.day, 23, 59, 59);
        break;
      case _FiltroPeriodo.todo:
        desde = null;
        hasta = null;
        break;
    }

    final filtrados = _todosLosPedidos.where((ped) {
      if (desde == null || hasta == null) return true;
      final fechaPed = _parsearFechaPedido(ped['creado_en']);
      if (fechaPed == null) return false;
      return !fechaPed.isBefore(desde) && !fechaPed.isAfter(hasta);
    }).toList();

    double totalBruto = 0.0;
    double totalValido = 0.0;
    int validos = 0;
    int cancelados = 0;
    final conteo = <String, int>{};
    final metodosMap = <String, _ResumenMetodoPago>{
      'Pago QR': _ResumenMetodoPago('Pago QR'),
      'Contra Entrega': _ResumenMetodoPago('Contra Entrega'),
    };
    final productosMap = <String, _ResumenProductoVendido>{};

    for (final est in _estadosCatalogo) {
      conteo[est['nombre'].toString()] = 0;
    }

    for (final ped in filtrados) {
      final double monto = (ped['total'] as num?)?.toDouble() ?? 0.0;
      final String estadoNom =
          ped['estados_pedido']?['nombre']?.toString() ?? 'Desconocido';
      final int estadoId = (ped['estado_id'] as num?)?.toInt() ?? 1;

      conteo[estadoNom] = (conteo[estadoNom] ?? 0) + 1;

      final bool esCancelado =
          estadoId == 5 || estadoNom.toLowerCase().contains('cancel');

      if (esCancelado) {
        cancelados++;
        continue;
      }

      validos++;
      totalBruto += monto;
      if (estadoId >= 2) {
        totalValido += monto;
      }

      // 1. Acumular por método de pago (QR vs. Contra Entrega)
      final metodoClave = _normalizarNombreMetodoPago(ped);
      final resumenMetodo =
          metodosMap.putIfAbsent(metodoClave, () => _ResumenMetodoPago(metodoClave));
      resumenMetodo.cantidadPedidos += 1;
      resumenMetodo.montoTotal += monto;

      // 2. Acumular productos más vendidos
      final detalles = List<FilaPedidoDB>.from(ped['detalle_pedidos'] ?? []);
      for (final det in detalles) {
        final int cant = (det['cantidad'] as num?)?.toInt() ?? 0;
        final double precioUnit =
            (det['precio_unitario'] as num?)?.toDouble() ?? 0.0;
        final varianteObj = det['variantes_producto'];
        final prodObj = varianteObj?['productos'];

        final String nombreProd =
            (prodObj?['nombre'] ?? 'Producto').toString().trim();
        final String marca =
            (prodObj?['marcas']?['nombre'] ?? '').toString().trim();
        final String talla = (varianteObj?['talla'] ?? '').toString().trim();
        final String color = (varianteObj?['color'] ?? '').toString().trim();
        final String varianteTxt = (talla.isEmpty && color.isEmpty)
            ? 'Estándar'
            : '$talla $color'.trim();

        final String llaveProd = '$nombreProd|$varianteTxt';
        final itemProd = productosMap.putIfAbsent(
          llaveProd,
          () => _ResumenProductoVendido(
            nombreProducto: nombreProd,
            marca: marca,
            variante: varianteTxt,
          ),
        );
        itemProd.unidadesVendidas += cant;
        itemProd.ingresosGenerados += cant * precioUnit;
      }
    }

    final rankingProductos = productosMap.values.toList()
      ..sort((a, b) {
        final cmpUnid = b.unidadesVendidas.compareTo(a.unidadesVendidas);
        if (cmpUnid != 0) return cmpUnid;
        return b.ingresosGenerados.compareTo(a.ingresosGenerados);
      });

    void asignar() {
      _periodoSeleccionado = nuevoPeriodo;
      _fechaInicio = desde;
      _fechaFin = hasta;
      _pedidosFiltrados = filtrados;
      _ingresosTotales = totalBruto;
      _ingresosConfirmados = totalValido;
      _pedidosValidosCount = validos;
      _pedidosCanceladosCount = cancelados;
      _conteoPorEstado
        ..clear()
        ..addAll(conteo);
      _resumenMetodosPago
        ..clear()
        ..addAll(metodosMap);
      _productosMasVendidos = rankingProductos;
    }

    if (actualizarState) {
      setState(asignar);
    } else {
      asignar();
    }
  }

  Future<void> _abrirModalFechasPersonalizadas() async {
    final ahora = DateTime.now();
    DateTime tempInicio =
        _fechaInicio ?? ahora.subtract(const Duration(days: 7));
    DateTime tempFin = _fechaFin ?? ahora;

    final aplicado = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          title: const Row(
            children: [
              Icon(Icons.date_range_rounded, color: _azulKlein),
              SizedBox(width: 8),
              Text('Rango de Fechas', style: TextStyle(fontSize: 18)),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _FilaSelectorFechaModal(
                etiqueta: 'Fecha inicial (Desde)',
                fechaTexto: _formatearFechaCorta(tempInicio),
                onTap: () async {
                  final elegida = await showDatePicker(
                    context: ctx,
                    initialDate: tempInicio,
                    firstDate: DateTime(2024, 1, 1),
                    lastDate: DateTime(ahora.year + 1, 12, 31),
                  );
                  if (elegida != null) {
                    setModalState(() {
                      tempInicio = elegida;
                      if (tempInicio.isAfter(tempFin)) tempFin = tempInicio;
                    });
                  }
                },
              ),
              const SizedBox(height: 12),
              _FilaSelectorFechaModal(
                etiqueta: 'Fecha final (Hasta)',
                fechaTexto: _formatearFechaCorta(tempFin),
                onTap: () async {
                  final elegida = await showDatePicker(
                    context: ctx,
                    initialDate: tempFin,
                    firstDate: DateTime(2024, 1, 1),
                    lastDate: DateTime(ahora.year + 1, 12, 31),
                  );
                  if (elegida != null) {
                    setModalState(() {
                      tempFin = elegida;
                      if (tempFin.isBefore(tempInicio)) tempInicio = tempFin;
                    });
                  }
                },
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: _azulKlein),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Aplicar Filtro'),
            ),
          ],
        ),
      ),
    );

    if (aplicado == true) {
      _aplicarFiltroPeriodo(
        _FiltroPeriodo.personalizado,
        inicioCustom: tempInicio,
        finCustom: tempFin,
      );
    }
  }

  String _formatearFechaCorta(DateTime dt) {
    final d = dt.day.toString().padLeft(2, '0');
    final m = dt.month.toString().padLeft(2, '0');
    return '$d/$m/${dt.year}';
  }

  String _etiquetaPeriodoActual() {
    switch (_periodoSeleccionado) {
      case _FiltroPeriodo.hoy:
        return 'Hoy (${_formatearFechaCorta(DateTime.now())})';
      case _FiltroPeriodo.semana:
        return 'Últimos 7 días';
      case _FiltroPeriodo.mes:
        return 'Este mes';
      case _FiltroPeriodo.trimestre:
        return 'Últimos 3 meses';
      case _FiltroPeriodo.personalizado:
        if (_fechaInicio != null && _fechaFin != null) {
          return '${_formatearFechaCorta(_fechaInicio!)} — ${_formatearFechaCorta(_fechaFin!)}';
        }
        return 'Rango personalizado';
      case _FiltroPeriodo.todo:
        return 'Historial completo';
    }
  }

  String _sufijoArchivoPeriodo() {
    final hoy = DateTime.now().toIso8601String().split('T').first;
    switch (_periodoSeleccionado) {
      case _FiltroPeriodo.hoy:
        return 'Hoy_$hoy';
      case _FiltroPeriodo.semana:
        return 'Ultimos_7_Dias_$hoy';
      case _FiltroPeriodo.mes:
        return 'Mes_${hoy.substring(0, 7)}';
      case _FiltroPeriodo.trimestre:
        return 'Ultimos_3_Meses_$hoy';
      case _FiltroPeriodo.personalizado:
        if (_fechaInicio != null && _fechaFin != null) {
          final ini = _fechaInicio!.toIso8601String().split('T').first;
          final fin = _fechaFin!.toIso8601String().split('T').first;
          return '${ini}_al_$fin';
        }
        return hoy;
      case _FiltroPeriodo.todo:
        return 'Historico_$hoy';
    }
  }

  String _escaparCsv(String valor) {
    return valor.replaceAll('"', '""').replaceAll('\n', ' ').trim();
  }

  String _generarContenidoCsv() {
    final buffer = StringBuffer();
    final fechaGeneracion = _formatearFechaCorta(DateTime.now());

    // SECCIÓN 1: ENCABEZADO Y RESUMEN EJECUTIVO DE INGRESOS
    buffer.writeln(
        'REPORTE EJECUTIVO DE VENTAS TODOCLICK;Período: ${_etiquetaPeriodoActual()};Generado el: $fechaGeneracion');
    buffer.writeln();
    buffer.writeln('1. RESUMEN DE INGRESOS DEL PERÍODO');
    buffer.writeln('Indicador;Valor');
    buffer.writeln(
        'Ingresos Totales Activos (Bs.);${_ingresosTotales.toStringAsFixed(2)}');
    buffer.writeln(
        'Ingresos Validados / Entregados (Bs.);${_ingresosConfirmados.toStringAsFixed(2)}');
    buffer.writeln('Pedidos Válidos;$_pedidosValidosCount');
    buffer.writeln('Pedidos Cancelados;$_pedidosCanceladosCount');
    buffer.writeln('Total Órdenes en Período;${_pedidosFiltrados.length}');
    buffer.writeln();

    // SECCIÓN 2: DESGLOSE POR MÉTODO DE PAGO (QR VS. CONTRA ENTREGA)
    buffer.writeln('2. VENTAS POR MÉTODO DE PAGO (QR VS. CONTRA ENTREGA)');
    buffer.writeln('Método de Pago;Cantidad Pedidos;Monto Total (Bs.);Participación (%)');
    for (final metodo in _resumenMetodosPago.values) {
      final double pct = _ingresosTotales > 0
          ? (metodo.montoTotal / _ingresosTotales) * 100
          : 0.0;
      buffer.writeln(
          '"${_escaparCsv(metodo.nombre)}";${metodo.cantidadPedidos};${metodo.montoTotal.toStringAsFixed(2)};${pct.toStringAsFixed(1)}%');
    }
    buffer.writeln();

    // SECCIÓN 3: PRODUCTOS MÁS VENDIDOS
    buffer.writeln('3. PRODUCTOS MÁS VENDIDOS EN EL PERÍODO');
    buffer.writeln(
        'Puesto;Producto;Marca;Variante;Unidades Vendidas;Ingresos Generados (Bs.)');
    if (_productosMasVendidos.isEmpty) {
      buffer.writeln('1;"Sin productos vendidos en este período";"";"";0;0.00');
    } else {
      for (int i = 0; i < _productosMasVendidos.length; i++) {
        final item = _productosMasVendidos[i];
        buffer.writeln(
            '${i + 1};"${_escaparCsv(item.nombreProducto)}";"${_escaparCsv(item.marca)}";"${_escaparCsv(item.variante)}";${item.unidadesVendidas};${item.ingresosGenerados.toStringAsFixed(2)}');
      }
    }
    buffer.writeln();

    // SECCIÓN 4: DETALLE COMPLETO DE PEDIDOS DEL PERÍODO
    buffer.writeln('4. DETALLE DE PEDIDOS');
    buffer.writeln(
        'ID Pedido;Fecha;Cliente;Telefono;Ciudad;Zona/Direccion;Metodo Pago;Estado;Total (Bs.);Detalle Productos');

    for (final ped in _pedidosFiltrados) {
      final id = ped['id'];
      final fecha = (ped['creado_en'] ?? '').toString().split('T').first;
      final perfil = ped['perfiles'];
      final cliente = perfil != null
          ? '${perfil['primer_nombre']} ${perfil['apellido_paterno']}'
          : 'Cliente';
      final tel = (perfil?['telefono'] ?? '').toString();
      final dir = ped['direcciones'];
      final ciudad = (dir?['ciudad'] ?? '').toString();
      final calle = dir != null
          ? 'Zona ${dir['zona_barrio']}, ${dir['calle_numero']}'
          : '';
      final metodo = _normalizarNombreMetodoPago(ped);
      final estado = (ped['estados_pedido']?['nombre'] ?? '').toString();
      final total = (ped['total'] as num?)?.toStringAsFixed(2) ?? '0.00';

      final detalles = List<FilaPedidoDB>.from(ped['detalle_pedidos'] ?? []);
      final resumenItems = detalles.map((d) {
        final nom =
            d['variantes_producto']?['productos']?['nombre'] ?? 'Artículo';
        return '${d['cantidad']}x $nom';
      }).join(' | ');

      buffer.writeln(
          '$id;$fecha;"${_escaparCsv(cliente)}";"${_escaparCsv(tel)}";"${_escaparCsv(ciudad)}";"${_escaparCsv(calle)}";"${_escaparCsv(metodo)}";"${_escaparCsv(estado)}";$total;"${_escaparCsv(resumenItems)}"');
    }

    return buffer.toString();
  }

  Future<void> _exportarReporteVentas() async {
    if (_pedidosFiltrados.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No hay ventas registradas en el período seleccionado.'),
        ),
      );
      return;
    }

    setState(() => _exportando = true);
    try {
      final csv = _generarContenidoCsv();
      final sufijo = _sufijoArchivoPeriodo();
      await exportarCsvMultiplataforma(
        context,
        csv,
        'Reporte_Ventas_TodoClick_$sufijo.csv',
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error al exportar CSV: $e'),
          backgroundColor: Colors.red,
        ),
      );
    } finally {
      if (mounted) setState(() => _exportando = false);
    }
  }

  Widget _construirBarraSegmentada() {
    final opciones = <(_FiltroPeriodo, String)>[
      (_FiltroPeriodo.todo, 'Todo'),
      (_FiltroPeriodo.hoy, 'Hoy'),
      (_FiltroPeriodo.semana, '7 días'),
      (_FiltroPeriodo.mes, 'Este mes'),
      (_FiltroPeriodo.trimestre, '3 meses'),
      (_FiltroPeriodo.personalizado, 'Fechas'),
    ];

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // BARRA TIPO PÍLDORA DESLIZABLE (CONTROL SEGMENTADO)
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: const Color(0xFFF1F4F9),
              borderRadius: BorderRadius.circular(14),
            ),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: opciones.map((op) {
                  final periodo = op.$1;
                  final texto = op.$2;
                  final bool activo = _periodoSeleccionado == periodo;

                  return GestureDetector(
                    onTap: () {
                      if (periodo == _FiltroPeriodo.personalizado) {
                        _abrirModalFechasPersonalizadas();
                      } else {
                        _aplicarFiltroPeriodo(periodo);
                      }
                    },
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 8),
                      decoration: BoxDecoration(
                        color: activo ? _azulKlein : Colors.transparent,
                        borderRadius: BorderRadius.circular(10),
                        boxShadow: activo
                            ? [
                                BoxShadow(
                                  color: _azulKlein.withValues(alpha: 0.25),
                                  blurRadius: 6,
                                  offset: const Offset(0, 2),
                                ),
                              ]
                            : null,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (periodo == _FiltroPeriodo.personalizado) ...[
                            Icon(
                              Icons.calendar_month_rounded,
                              size: 15,
                              color: activo ? Colors.white : _azulKlein,
                            ),
                            const SizedBox(width: 5),
                          ],
                          Text(
                            texto,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight:
                                  activo ? FontWeight.bold : FontWeight.w600,
                              color: activo
                                  ? Colors.white
                                  : const Color(0xFF4A5568),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
          ),
          const SizedBox(height: 12),

          // RESUMEN LIMPIO + ACCIÓN DE DESCARGA
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _etiquetaPeriodoActual(),
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF1A202C),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${_pedidosFiltrados.length} ${_pedidosFiltrados.length == 1 ? 'pedido encontrado' : 'pedidos encontrados'} • CSV incluye ingresos, métodos de pago y top productos',
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.grey.shade600,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              if (widget.incrustadoEnPanel)
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: _naranjaPapaya,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 11),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: _exportando ? null : _exportarReporteVentas,
                  icon: _exportando
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                              strokeWidth: 2, color: Colors.white),
                        )
                      : const Icon(Icons.download_rounded, size: 18),
                  label: Text(
                    _exportando ? 'Generando...' : 'Exportar CSV',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _construirSeccionMetodosPago() {
    final qr = _resumenMetodosPago['Pago QR'] ?? _ResumenMetodoPago('Pago QR');
    final contra = _resumenMetodosPago['Contra Entrega'] ??
        _ResumenMetodoPago('Contra Entrega');

    final double pctQr =
        _ingresosTotales > 0 ? (qr.montoTotal / _ingresosTotales) : 0.0;
    final double pctContra =
        _ingresosTotales > 0 ? (contra.montoTotal / _ingresosTotales) : 0.0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Ventas por Método de Pago (QR vs. Contra Entrega)',
          style: GoogleFonts.poppins(fontSize: 17, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 10),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                _FilaMetodoPago(
                  titulo: 'Pago con QR Bancario',
                  icono: Icons.qr_code_2_rounded,
                  color: _azulKlein,
                  cantidad: qr.cantidadPedidos,
                  monto: qr.montoTotal,
                  porcentaje: pctQr,
                ),
                const Divider(height: 22),
                _FilaMetodoPago(
                  titulo: 'Pago Contra Entrega',
                  icono: Icons.local_shipping_outlined,
                  color: _naranjaPapaya,
                  cantidad: contra.cantidadPedidos,
                  monto: contra.montoTotal,
                  porcentaje: pctContra,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _construirSeccionProductosMasVendidos() {
    final topMostrar = _productosMasVendidos.take(5).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Productos Más Vendidos (Período)',
                style: GoogleFonts.poppins(
                    fontSize: 17, fontWeight: FontWeight.bold),
              ),
            ),
            if (_productosMasVendidos.isNotEmpty)
              Text(
                'Top ${topMostrar.length} de ${_productosMasVendidos.length}',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: Colors.grey.shade600,
                ),
              ),
          ],
        ),
        const SizedBox(height: 10),
        if (topMostrar.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Row(
                children: [
                  Icon(Icons.inventory_2_outlined, color: Colors.grey),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                        'Aún no hay productos vendidos en el período seleccionado.'),
                  ),
                ],
              ),
            ),
          )
        else
          ...List.generate(topMostrar.length, (idx) {
            final item = topMostrar[idx];
            final bool esPrimero = idx == 0;

            return Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                leading: CircleAvatar(
                  backgroundColor: esPrimero
                      ? _naranjaPapaya
                      : _azulKlein.withValues(alpha: 0.12),
                  child: Text(
                    '#${idx + 1}',
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 13,
                      color: esPrimero ? Colors.white : _azulKlein,
                    ),
                  ),
                ),
                title: Text(
                  item.nombreProducto,
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                subtitle: Text(
                  [
                    if (item.marca.isNotEmpty) item.marca,
                    'Variante: ${item.variante}',
                  ].join(' • '),
                ),
                trailing: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      '${item.unidadesVendidas} unid.',
                      style: GoogleFonts.poppins(
                        fontWeight: FontWeight.w800,
                        fontSize: 13.5,
                        color: _azulKlein,
                      ),
                    ),
                    Text(
                      'Bs. ${item.ingresosGenerados.toStringAsFixed(2)}',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: Colors.green.shade700,
                      ),
                    ),
                  ],
                ),
              ),
            );
          }),
      ],
    );
  }

  Widget _construirContenido() {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 960),
        child: _cargando
            ? const Center(child: CircularProgressIndicator())
            : RefreshIndicator(
                onRefresh: _cargarMetricas,
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 84),
                  children: [
                    // 0. BARRA SEGMENTADA MODERNA DE PERÍODOS + EXPORTAR CSV
                    _construirBarraSegmentada(),

                    // 1. TARJETAS KPI BENTO PRINCIPALES
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final double anchoTarjeta = constraints.maxWidth < 500
                            ? (constraints.maxWidth - 14) / 2
                            : 215;
                        return Wrap(
                          spacing: 14,
                          runSpacing: 14,
                          children: [
                            _TarjetaKpi(
                              ancho: anchoTarjeta,
                              titulo: 'Ingresos Totales (Activos)',
                              valor:
                                  'Bs. ${_ingresosTotales.toStringAsFixed(2)}',
                              subtitulo:
                                  'Pedidos activos en el período elegido',
                              icono: Icons.monetization_on,
                              color: _azulKlein,
                            ),
                            _TarjetaKpi(
                              ancho: anchoTarjeta,
                              titulo: 'Ingresos Validados',
                              valor:
                                  'Bs. ${_ingresosConfirmados.toStringAsFixed(2)}',
                              subtitulo: 'Pedidos confirmados / entregados',
                              icono: Icons.verified,
                              color: Colors.green.shade700,
                            ),
                            _TarjetaKpi(
                              ancho: anchoTarjeta,
                              titulo: 'Total de Órdenes',
                              valor: '${_pedidosFiltrados.length}',
                              subtitulo: 'Órdenes del período seleccionado',
                              icono: Icons.shopping_bag,
                              color: _naranjaPapaya,
                            ),
                            _TarjetaKpi(
                              ancho: anchoTarjeta,
                              titulo: 'Alertas Bajo Stock',
                              valor: '${_alertasStock.length}',
                              subtitulo: 'Variantes con 3 o menos unidades',
                              icono: Icons.warning_amber_rounded,
                              color: _alertasStock.isEmpty
                                  ? Colors.grey.shade700
                                  : Colors.red.shade700,
                            ),
                          ],
                        );
                      },
                    ),
                    const SizedBox(height: 24),

                    // 2. VENTAS POR MÉTODO DE PAGO (QR VS. CONTRA ENTREGA)
                    _construirSeccionMetodosPago(),
                    const SizedBox(height: 24),

                    // 3. PRODUCTOS MÁS VENDIDOS EN EL PERÍODO
                    _construirSeccionProductosMasVendidos(),
                    const SizedBox(height: 24),

                    // 4. CANTIDAD DE PEDIDOS POR ESTADO
                    Text(
                      'Pedidos por Estado',
                      style: GoogleFonts.poppins(
                          fontSize: 17, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 10),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: _conteoPorEstado.isEmpty
                            ? const Text('Sin datos de estados.')
                            : Wrap(
                                spacing: 12,
                                runSpacing: 12,
                                children: _conteoPorEstado.entries.map((entry) {
                                  return Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 16, vertical: 12),
                                    decoration: BoxDecoration(
                                      color: _azulKlein.withValues(alpha: 0.06),
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(
                                          color: _azulKlein.withValues(
                                              alpha: 0.16)),
                                    ),
                                    child: Column(
                                      children: [
                                        Text(
                                          '${entry.value}',
                                          style: GoogleFonts.poppins(
                                            fontSize: 22,
                                            fontWeight: FontWeight.w800,
                                            color: _azulKlein,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          entry.key.toUpperCase(),
                                          style: const TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ],
                                    ),
                                  );
                                }).toList(),
                              ),
                      ),
                    ),
                    const SizedBox(height: 24),

                    // 5. ALERTAS DE BAJO STOCK
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Alertas de Inventario (Stock ≤ 3)',
                            style: GoogleFonts.poppins(
                                fontSize: 17, fontWeight: FontWeight.bold),
                          ),
                        ),
                        if (_alertasStock.isNotEmpty)
                          Chip(
                            label: Text(
                              '${_alertasStock.length} alertas',
                              style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold),
                            ),
                            backgroundColor: _naranjaPapaya,
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    if (_alertasStock.isEmpty)
                      const Card(
                        child: Padding(
                          padding: EdgeInsets.all(16),
                          child: Row(
                            children: [
                              Icon(Icons.check_circle, color: Colors.green),
                              SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                    'Todo el inventario cuenta con más de 3 unidades disponibles.'),
                              ),
                            ],
                          ),
                        ),
                      )
                    else
                      ..._alertasStock.map((item) {
                        final int stock = item['stock'] as int;
                        final bool agotado = stock == 0;
                        return Card(
                          margin: const EdgeInsets.only(bottom: 8),
                          child: ListTile(
                            leading: CircleAvatar(
                              backgroundColor: agotado
                                  ? Colors.red.shade100
                                  : Colors.orange.shade100,
                              child: Icon(
                                agotado
                                    ? Icons.error_outline
                                    : Icons.warning_amber,
                                color: agotado
                                    ? Colors.red
                                    : Colors.orange.shade900,
                              ),
                            ),
                            title: Text(
                              item['producto'].toString(),
                              style:
                                  const TextStyle(fontWeight: FontWeight.bold),
                            ),
                            subtitle: Text(
                              '${item['categoria']} • Variante: ${item['variante']}',
                            ),
                            trailing: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 12, vertical: 6),
                              decoration: BoxDecoration(
                                color: agotado
                                    ? Colors.red.shade700
                                    : _naranjaPapaya,
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Text(
                                agotado ? 'AGOTADO (0)' : '$stock unid.',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                          ),
                        );
                      }),
                  ],
                ),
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
        title: const Text('Dashboard de Métricas y Reportes'),
        backgroundColor: _azulKlein,
        foregroundColor: Colors.white,
        actions: [
          FilledButton.tonalIcon(
            onPressed: (_cargando || _exportando) ? null : _exportarReporteVentas,
            icon: const Icon(Icons.download),
            label: const Text('Exportar CSV'),
          ),
          const SizedBox(width: 8),
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Actualizar métricas',
            onPressed: _cargarMetricas,
          ),
        ],
      ),
      body: _construirContenido(),
    );
  }
}

class _FilaMetodoPago extends StatelessWidget {
  final String titulo;
  final IconData icono;
  final Color color;
  final int cantidad;
  final double monto;
  final double porcentaje;

  const _FilaMetodoPago({
    required this.titulo,
    required this.icono,
    required this.color,
    required this.cantidad,
    required this.monto,
    required this.porcentaje,
  });

  @override
  Widget build(BuildContext context) {
    final String pctTexto = '${(porcentaje * 100).toStringAsFixed(1)}%';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            CircleAvatar(
              radius: 18,
              backgroundColor: color.withValues(alpha: 0.12),
              child: Icon(icono, color: color, size: 20),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    titulo,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                    ),
                  ),
                  Text(
                    '$cantidad ${cantidad == 1 ? 'pedido' : 'pedidos'} ($pctTexto)',
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.grey.shade600,
                    ),
                  ),
                ],
              ),
            ),
            Text(
              'Bs. ${monto.toStringAsFixed(2)}',
              style: GoogleFonts.poppins(
                fontWeight: FontWeight.w800,
                fontSize: 15,
                color: color,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: LinearProgressIndicator(
            value: porcentaje.clamp(0.0, 1.0),
            minHeight: 7,
            backgroundColor: color.withValues(alpha: 0.12),
            valueColor: AlwaysStoppedAnimation<Color>(color),
          ),
        ),
      ],
    );
  }
}

class _FilaSelectorFechaModal extends StatelessWidget {
  final String etiqueta;
  final String fechaTexto;
  final VoidCallback onTap;

  const _FilaSelectorFechaModal({
    required this.etiqueta,
    required this.fechaTexto,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    const Color azulKlein = Color(0xFF0033AA);

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: const Color(0xFFF7F9FC),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.grey.shade300),
        ),
        child: Row(
          children: [
            const Icon(Icons.event_available, color: azulKlein, size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    etiqueta,
                    style: TextStyle(fontSize: 11.5, color: Colors.grey.shade600),
                  ),
                  Text(
                    fechaTexto,
                    style: const TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF1A202C),
                    ),
                  ),
                ],
              ),
            ),
            const Text(
              'Cambiar',
              style: TextStyle(
                color: azulKlein,
                fontWeight: FontWeight.bold,
                fontSize: 12.5,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TarjetaKpi extends StatelessWidget {
  final double ancho;
  final String titulo;
  final String valor;
  final String subtitulo;
  final IconData icono;
  final Color color;

  const _TarjetaKpi({
    required this.ancho,
    required this.titulo,
    required this.valor,
    required this.subtitulo,
    required this.icono,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: ancho,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CircleAvatar(
                backgroundColor: color.withValues(alpha: 0.12),
                child: Icon(icono, color: color),
              ),
              const SizedBox(height: 12),
              Text(
                titulo,
                style: TextStyle(
                  fontSize: 13,
                  color: Colors.grey.shade700,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                valor,
                style: GoogleFonts.poppins(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: color,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                subtitulo,
                style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
              ),
            ],
          ),
        ),
      ),
    );
  }
}