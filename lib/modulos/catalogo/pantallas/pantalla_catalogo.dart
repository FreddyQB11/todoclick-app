import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import '../../../nucleo/configuracion/configuracion_supabase.dart';
import '../../administrador/servicios/servicio_admin_productos.dart';
import '../../autenticacion/servicios/servicio_autenticacion.dart';
import '../../carrito/modelos/item_carrito.dart';
import '../../carrito/proveedores/proveedor_carrito.dart';
import '../../perfil/servicios/servicio_perfil_favoritos.dart';

enum OrdenCatalogo {
  masRecientes('Más recientes'),
  menorPrecio('Menor precio'),
  mayorPrecio('Mayor precio'),
  alfabetico('Nombre A-Z');

  final String etiqueta;
  const OrdenCatalogo(this.etiqueta);
}

enum RangoPrecioFiltro {
  todos('Todos los precios'),
  hasta100('Hasta Bs. 100'),
  entre100y300('Bs. 100 - 300'),
  masDe300('Más de Bs. 300');

  final String etiqueta;
  const RangoPrecioFiltro(this.etiqueta);
}

class PantallaCatalogo extends StatefulWidget {
  const PantallaCatalogo({super.key});

  @override
  State<PantallaCatalogo> createState() => _PantallaCatalogoState();
}

class _PantallaCatalogoState extends State<PantallaCatalogo>
    with WidgetsBindingObserver {
  final _servicio = ServicioAdminProductos();
  final _servicioFav = ServicioPerfilFavoritos();
  final _servicioAuth = ServicioAutenticacion();
  final _buscadorCtrl = TextEditingController();
  final _focusBuscador = FocusNode();

  List<FilaDB> _categorias = [];
  List<FilaDB> _marcas = [];
  List<FilaDB> _productos = [];
  Set<int> _idsFavoritos = {};
  String _nombreUsuario = '';

  int? _categoriaFiltro;
  int? _marcaFiltro;
  RangoPrecioFiltro _rangoPrecio = RangoPrecioFiltro.todos;
  OrdenCatalogo _ordenActual = OrdenCatalogo.masRecientes;

  String _textoBusqueda = '';
  bool _mostrarSugerencias = false;
  bool _cargando = true;

  static const Color _azulKlein = Color(0xFF0033AA);
  static const Color _naranjaPapaya = Color(0xFFFF7711);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _focusBuscador.addListener(() {
      if (mounted) {
        setState(() {
          _mostrarSugerencias =
              _focusBuscador.hasFocus && _textoBusqueda.trim().isNotEmpty;
        });
      }
    });
    _cargarCatalogo();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _buscadorCtrl.dispose();
    _focusBuscador.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _cargarCatalogo(silencioso: true);
    }
  }

  Future<void> _cargarCatalogo({bool silencioso = false}) async {
    if (!silencioso) {
      setState(() => _cargando = true);
    }
    try {
      final usuario = ConfiguracionSupabase.cliente.auth.currentUser;
      Set<int> favs = {};
      String nombreCompleto = '';

      if (usuario != null) {
        favs = await _servicioFav.obtenerIdsFavoritos();
        final perfil = await _servicioAuth.obtenerPerfilActual();
        if (perfil != null) {
          final pNombre = (perfil['primer_nombre'] ?? '').toString().trim();
          final aPaterno = (perfil['apellido_paterno'] ?? '').toString().trim();
          nombreCompleto = '$pNombre $aPaterno'.trim();
        }
      }

      final cats = await _servicio.obtenerCategorias();
      final mrcs = await _servicio.obtenerMarcas();
      final prods = await _servicio.listarProductosConDetalle();
      if (!mounted) return;
      setState(() {
        _idsFavoritos = favs;
        _nombreUsuario = nombreCompleto;
        _categorias = cats;
        _marcas = mrcs;
        _productos = prods.where((p) => p['activo'] == true).toList();
        _cargando = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _cargando = false);
      if (!silencioso) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error al cargar catálogo: $e')),
        );
      }
    }
  }

  Future<void> _alternarFavoritoProducto(int productoId) async {
    try {
      final agregado = await _servicioFav.alternarFavorito(productoId);
      if (!mounted) return;
      setState(() {
        if (agregado) {
          _idsFavoritos.add(productoId);
        } else {
          _idsFavoritos.remove(productoId);
        }
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          duration: const Duration(seconds: 1),
          content: Text(agregado
              ? 'Agregado a Mis Favoritos'
              : 'Quitado de Mis Favoritos'),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error con favoritos: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  List<FilaDB> _obtenerFotosOrdenadas(FilaDB producto) {
    final imgs = List<FilaDB>.from(producto['imagenes_producto'] ?? []);
    imgs.sort((a, b) {
      final bool aPrin = a['es_principal'] == true;
      final bool bPrin = b['es_principal'] == true;
      if (aPrin && !bPrin) return -1;
      if (!aPrin && bPrin) return 1;
      return (a['orden'] ?? 99).compareTo(b['orden'] ?? 99);
    });
    return imgs;
  }

  bool get _hayFiltrosActivos =>
      _categoriaFiltro != null ||
      _marcaFiltro != null ||
      _rangoPrecio != RangoPrecioFiltro.todos ||
      _textoBusqueda.trim().isNotEmpty;

  void _limpiarTodosLosFiltros() {
    _buscadorCtrl.clear();
    _focusBuscador.unfocus();
    setState(() {
      _categoriaFiltro = null;
      _marcaFiltro = null;
      _rangoPrecio = RangoPrecioFiltro.todos;
      _textoBusqueda = '';
      _mostrarSugerencias = false;
    });
  }

  List<FilaDB> get _sugerenciasPredictivas {
    final q = _textoBusqueda.trim().toLowerCase();
    if (q.isEmpty) return [];
    return _productos
        .where((p) {
          final nom = (p['nombre'] ?? '').toString().toLowerCase();
          final marca =
              (p['marcas']?['nombre'] ?? '').toString().toLowerCase();
          final cat =
              (p['categorias']?['nombre'] ?? '').toString().toLowerCase();
          return nom.contains(q) || marca.contains(q) || cat.contains(q);
        })
        .take(5)
        .toList();
  }

  List<FilaDB> get _productosFiltradosYOrdenados {
    final q = _textoBusqueda.trim().toLowerCase();

    final lista = _productos.where((p) {
      // Filtro por Categoría
      if (_categoriaFiltro != null) {
        final catId = (p['categorias']?['id'] as num?)?.toInt();
        if (catId != _categoriaFiltro) return false;
      }

      // Filtro por Marca
      if (_marcaFiltro != null) {
        final marcaId = (p['marcas']?['id'] as num?)?.toInt();
        if (marcaId != _marcaFiltro) return false;
      }

      // Filtro por Rango de Precio
      final double precio = (p['precio_base'] as num?)?.toDouble() ?? 0.0;
      switch (_rangoPrecio) {
        case RangoPrecioFiltro.hasta100:
          if (precio > 100) return false;
          break;
        case RangoPrecioFiltro.entre100y300:
          if (precio < 100 || precio > 300) return false;
          break;
        case RangoPrecioFiltro.masDe300:
          if (precio <= 300) return false;
          break;
        case RangoPrecioFiltro.todos:
          break;
      }

      // Filtro por Búsqueda
      if (q.isEmpty) return true;
      final nom = (p['nombre'] ?? '').toString().toLowerCase();
      final desc = (p['descripcion'] ?? '').toString().toLowerCase();
      final marca = (p['marcas']?['nombre'] ?? '').toString().toLowerCase();
      final cat = (p['categorias']?['nombre'] ?? '').toString().toLowerCase();
      return nom.contains(q) ||
          desc.contains(q) ||
          marca.contains(q) ||
          cat.contains(q);
    }).toList();

    // Ordenamiento
    switch (_ordenActual) {
      case OrdenCatalogo.masRecientes:
        lista.sort(
            (a, b) => (b['id'] as num).compareTo(a['id'] as num));
        break;
      case OrdenCatalogo.menorPrecio:
        lista.sort((a, b) => (a['precio_base'] as num)
            .compareTo(b['precio_base'] as num));
        break;
      case OrdenCatalogo.mayorPrecio:
        lista.sort((a, b) => (b['precio_base'] as num)
            .compareTo(a['precio_base'] as num));
        break;
      case OrdenCatalogo.alfabetico:
        lista.sort((a, b) => a['nombre']
            .toString()
            .toLowerCase()
            .compareTo(b['nombre'].toString().toLowerCase()));
        break;
    }

    return lista;
  }

  void _abrirDetalleProducto(FilaDB producto) {
    _focusBuscador.unfocus();
    setState(() => _mostrarSugerencias = false);

    final int prodId = (producto['id'] as num).toInt();
    final fotos = _obtenerFotosOrdenadas(producto);
    final variantes = List<FilaDB>.from(producto['variantes_producto'] ?? []);
    int fotoActiva = 0;
    FilaDB? varianteElegida = variantes.isNotEmpty ? variantes.first : null;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          final double precioBase =
              (producto['precio_base'] as num).toDouble();
          final double precioExtra =
              (varianteElegida?['precio_extra'] as num?)?.toDouble() ?? 0.0;
          final double precioFinal = precioBase + precioExtra;
          final int stockDisp =
              (varianteElegida?['stock'] as num?)?.toInt() ?? 0;
          final bool esFavoritoModal = _idsFavoritos.contains(prodId);

          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: DraggableScrollableSheet(
                expand: false,
                initialChildSize: 0.90,
                maxChildSize: 0.95,
                builder: (_, scrollCtrl) => ListView(
                  controller: scrollCtrl,
                  padding: const EdgeInsets.all(24),
                  children: [
                    SizedBox(
                      height: 280,
                      child: Stack(
                        children: [
                          Positioned.fill(
                            child: fotos.isEmpty
                                ? const Center(
                                    child: Icon(Icons.image, size: 64))
                                : PageView.builder(
                                    itemCount: fotos.length,
                                    onPageChanged: (idx) =>
                                        setModalState(() => fotoActiva = idx),
                                    itemBuilder: (_, idx) => ClipRRect(
                                      borderRadius: BorderRadius.circular(16),
                                      child: Image.network(
                                        fotos[idx]['url_imagen'].toString(),
                                        fit: BoxFit.contain,
                                      ),
                                    ),
                                  ),
                          ),
                          Positioned(
                            top: 8,
                            right: 8,
                            child: CircleAvatar(
                              backgroundColor:
                                  Colors.white.withValues(alpha: 0.95),
                              radius: 22,
                              child: IconButton(
                                icon: Icon(
                                  esFavoritoModal
                                      ? Icons.favorite
                                      : Icons.favorite_border,
                                  color: esFavoritoModal
                                      ? Colors.red
                                      : Colors.grey.shade700,
                                  size: 24,
                                ),
                                tooltip: esFavoritoModal
                                    ? 'Quitar de favoritos'
                                    : 'Guardar en favoritos',
                                onPressed: () async {
                                  await _alternarFavoritoProducto(prodId);
                                  if (ctx.mounted) {
                                    setModalState(() {});
                                  }
                                },
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    if (fotos.length > 1)
                      SizedBox(
                        height: 60,
                        child: Center(
                          child: ListView.separated(
                            shrinkWrap: true,
                            scrollDirection: Axis.horizontal,
                            itemCount: fotos.length,
                            separatorBuilder: (_, __) =>
                                const SizedBox(width: 8),
                            itemBuilder: (_, idx) => Container(
                              decoration: BoxDecoration(
                                border: Border.all(
                                  color: fotoActiva == idx
                                      ? _azulKlein
                                      : Colors.grey.shade300,
                                  width: fotoActiva == idx ? 2.5 : 1,
                                ),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(8),
                                child: Image.network(
                                  fotos[idx]['url_imagen'].toString(),
                                  width: 54,
                                  height: 54,
                                  fit: BoxFit.cover,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    const SizedBox(height: 16),
                    Text(
                      '${producto['categorias']?['nombre'] ?? ''} • ${producto['marcas']?['nombre'] ?? ''}',
                      style: TextStyle(
                          color: Colors.grey.shade600,
                          fontSize: 13,
                          fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Text(
                            producto['nombre'].toString(),
                            style: const TextStyle(
                                fontSize: 22, fontWeight: FontWeight.bold),
                          ),
                        ),
                        const SizedBox(width: 8),
                        OutlinedButton.icon(
                          onPressed: () async {
                            await _alternarFavoritoProducto(prodId);
                            if (ctx.mounted) {
                              setModalState(() {});
                            }
                          },
                          style: OutlinedButton.styleFrom(
                            foregroundColor:
                                esFavoritoModal ? Colors.red : _azulKlein,
                            side: BorderSide(
                              color: esFavoritoModal ? Colors.red : _azulKlein,
                            ),
                          ),
                          icon: Icon(
                            esFavoritoModal
                                ? Icons.favorite
                                : Icons.favorite_border,
                            size: 18,
                          ),
                          label: Text(esFavoritoModal ? 'Guardado' : 'Guardar'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Bs. ${precioFinal.toStringAsFixed(2)}',
                      style: const TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w900,
                        color: _naranjaPapaya,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      (producto['descripcion'] ?? '').toString(),
                      style: const TextStyle(
                          fontSize: 15, height: 1.4, color: Colors.black87),
                    ),
                    const Divider(height: 28),
                    const Text(
                      'Selecciona opción / disponibilidad:',
                      style:
                          TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: variantes.map((v) {
                        final talla = v['talla']?.toString() ?? '';
                        final color = v['color']?.toString() ?? '';
                        final etiqueta = (talla.isEmpty && color.isEmpty)
                            ? 'Estándar (${v['stock']} disp.)'
                            : '$talla $color (${v['stock']} disp.)'.trim();
                        final seleccionada =
                            varianteElegida?['id'] == v['id'];

                        return ChoiceChip(
                          label: Text(etiqueta),
                          selected: seleccionada,
                          onSelected: (_) =>
                              setModalState(() => varianteElegida = v),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 28),
                    FilledButton.icon(
                      onPressed: (varianteElegida == null || stockDisp <= 0)
                          ? null
                          : () {
                              final talla =
                                  varianteElegida!['talla']?.toString() ?? '';
                              final color =
                                  varianteElegida!['color']?.toString() ?? '';
                              final descVar = (talla.isEmpty && color.isEmpty)
                                  ? 'Estándar'
                                  : '$talla $color'.trim();

                              final agregado = context
                                  .read<ProveedorCarrito>()
                                  .agregarProducto(
                                    ItemCarrito(
                                      productoId:
                                          (producto['id'] as num).toInt(),
                                      varianteId: (varianteElegida!['id'] as num)
                                          .toInt(),
                                      nombreProducto:
                                          producto['nombre'].toString(),
                                      descripcionVariante: descVar,
                                      urlPortada: fotos.isNotEmpty
                                          ? fotos.first['url_imagen']
                                              .toString()
                                          : '',
                                      precioUnitario: precioFinal,
                                      stockDisponible: stockDisp,
                                    ),
                                  );

                              Navigator.pop(ctx);
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(agregado
                                      ? 'Agregado al carrito de TodoClick'
                                      : 'Stock máximo alcanzado para este artículo'),
                                  backgroundColor:
                                      agregado ? Colors.green : Colors.orange,
                                ),
                              );
                            },
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 16),
                      ),
                      icon: const Icon(Icons.add_shopping_cart),
                      label: Text(
                        stockDisp > 0
                            ? 'Agregar al Carrito'
                            : 'Sin stock disponible',
                        style: const TextStyle(
                            fontSize: 16, fontWeight: FontWeight.bold),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _construirBuscadorPredictivo() {
    final sugerencias = _sugerenciasPredictivas;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _buscadorCtrl,
                  focusNode: _focusBuscador,
                  onChanged: (valor) {
                    setState(() {
                      _textoBusqueda = valor;
                      _mostrarSugerencias =
                          _focusBuscador.hasFocus && valor.trim().isNotEmpty;
                    });
                  },
                  onSubmitted: (_) {
                    setState(() => _mostrarSugerencias = false);
                  },
                  decoration: InputDecoration(
                    hintText: 'Buscar productos, marcas o categorías...',
                    prefixIcon: const Icon(Icons.search, color: _azulKlein),
                    suffixIcon: _textoBusqueda.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.clear),
                            tooltip: 'Limpiar búsqueda',
                            onPressed: () {
                              _buscadorCtrl.clear();
                              setState(() {
                                _textoBusqueda = '';
                                _mostrarSugerencias = false;
                              });
                            },
                          )
                        : null,
                    filled: true,
                    fillColor: Colors.white,
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 10),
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
                onPressed: () => _cargarCatalogo(),
                tooltip: 'Actualizar catálogo',
                icon: const Icon(Icons.refresh, color: _azulKlein),
              ),
            ],
          ),
          if (_mostrarSugerencias && sugerencias.isNotEmpty)
            Container(
              margin: const EdgeInsets.only(top: 6),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Colors.grey.shade300),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.08),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: sugerencias.length,
                separatorBuilder: (_, __) =>
                    Divider(height: 1, color: Colors.grey.shade200),
                itemBuilder: (context, idx) {
                  final item = sugerencias[idx];
                  final fotos = _obtenerFotosOrdenadas(item);
                  final thumb = fotos.isNotEmpty
                      ? fotos.first['url_imagen'].toString()
                      : '';
                  return ListTile(
                    dense: true,
                    leading: ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: thumb.isNotEmpty
                          ? Image.network(thumb,
                              width: 38, height: 38, fit: BoxFit.cover)
                          : Container(
                              width: 38,
                              height: 38,
                              color: Colors.grey.shade100,
                              child: const Icon(Icons.shopping_bag_outlined,
                                  size: 20),
                            ),
                    ),
                    title: Text(
                      item['nombre'].toString(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    subtitle: Text(
                      '${item['marcas']?['nombre'] ?? ''} • ${item['categorias']?['nombre'] ?? ''}',
                      style: const TextStyle(fontSize: 11.5),
                    ),
                    trailing: Text(
                      'Bs. ${item['precio_base']}',
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        color: _naranjaPapaya,
                        fontSize: 13,
                      ),
                    ),
                    onTap: () => _abrirDetalleProducto(item),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }

  Widget _construirBarraFiltrosYOrden(int totalResultados) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Fila 1: Chips de Categorías
        SizedBox(
          height: 46,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            children: [
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  label: const Text('Todas las categorías'),
                  selected: _categoriaFiltro == null,
                  onSelected: (_) => setState(() => _categoriaFiltro = null),
                ),
              ),
              ..._categorias.map((c) => Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(c['nombre'].toString()),
                      selected: _categoriaFiltro == c['id'],
                      onSelected: (_) => setState(() => _categoriaFiltro =
                          _categoriaFiltro == c['id']
                              ? null
                              : (c['id'] as num).toInt()),
                    ),
                  )),
            ],
          ),
        ),

        // Fila 2: Chips rápidos de Ordenamiento, Rango de Precio y Marca (CENTRADOS)
        SizedBox(
          height: 44,
          child: Center(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  // Chip de Ordenamiento Rápido
                  PopupMenuButton<OrdenCatalogo>(
                    initialValue: _ordenActual,
                    onSelected: (nuevoOrden) =>
                        setState(() => _ordenActual = nuevoOrden),
                    itemBuilder: (context) => OrdenCatalogo.values
                        .map((ord) => PopupMenuItem(
                              value: ord,
                              child: Row(
                                children: [
                                  Icon(
                                    _ordenActual == ord
                                        ? Icons.radio_button_checked
                                        : Icons.radio_button_unchecked,
                                    size: 18,
                                    color: _azulKlein,
                                  ),
                                  const SizedBox(width: 8),
                                  Text(ord.etiqueta),
                                ],
                              ),
                            ))
                        .toList(),
                    child: Chip(
                      avatar:
                          const Icon(Icons.sort, size: 16, color: _azulKlein),
                      label: Text(
                        _ordenActual.etiqueta,
                        style: const TextStyle(
                            fontSize: 12.5, fontWeight: FontWeight.w600),
                      ),
                      backgroundColor: const Color(0xFFEFF4FF),
                      side:
                          BorderSide(color: _azulKlein.withValues(alpha: 0.3)),
                    ),
                  ),

                  const SizedBox(width: 8),

                  // Chip de Rango de Precio
                  PopupMenuButton<RangoPrecioFiltro>(
                    initialValue: _rangoPrecio,
                    onSelected: (nuevoRango) =>
                        setState(() => _rangoPrecio = nuevoRango),
                    itemBuilder: (context) => RangoPrecioFiltro.values
                        .map((r) => PopupMenuItem(
                              value: r,
                              child: Row(
                                children: [
                                  Icon(
                                    _rangoPrecio == r
                                        ? Icons.check_circle
                                        : Icons.circle_outlined,
                                    size: 18,
                                    color: _naranjaPapaya,
                                  ),
                                  const SizedBox(width: 8),
                                  Text(r.etiqueta),
                                ],
                              ),
                            ))
                        .toList(),
                    child: Chip(
                      avatar: Icon(
                        Icons.payments_outlined,
                        size: 16,
                        color: _rangoPrecio != RangoPrecioFiltro.todos
                            ? Colors.white
                            : _azulKlein,
                      ),
                      label: Text(
                        _rangoPrecio == RangoPrecioFiltro.todos
                            ? 'Precio'
                            : _rangoPrecio.etiqueta,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: _rangoPrecio != RangoPrecioFiltro.todos
                              ? Colors.white
                              : Colors.black87,
                        ),
                      ),
                      backgroundColor: _rangoPrecio != RangoPrecioFiltro.todos
                          ? _naranjaPapaya
                          : Colors.white,
                    ),
                  ),

                  // Chip desplegable de Marca
                  if (_marcas.isNotEmpty) ...[
                    const SizedBox(width: 8),
                    PopupMenuButton<int?>(
                      initialValue: _marcaFiltro,
                      onSelected: (marcaId) =>
                          setState(() => _marcaFiltro = marcaId),
                      itemBuilder: (context) => [
                        const PopupMenuItem<int?>(
                          value: null,
                          child: Text('Todas las marcas'),
                        ),
                        ..._marcas.map((m) => PopupMenuItem<int?>(
                              value: (m['id'] as num).toInt(),
                              child: Text(m['nombre'].toString()),
                            )),
                      ],
                      child: Chip(
                        avatar: Icon(
                          Icons.sell_outlined,
                          size: 16,
                          color:
                              _marcaFiltro != null ? Colors.white : _azulKlein,
                        ),
                        label: Text(
                          _marcaFiltro == null
                              ? 'Marca'
                              : (_marcas.firstWhere(
                                      (m) => m['id'] == _marcaFiltro,
                                      orElse: () =>
                                          {'nombre': 'Marca'})['nombre']
                                  .toString()),
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: _marcaFiltro != null
                                ? Colors.white
                                : Colors.black87,
                          ),
                        ),
                        backgroundColor:
                            _marcaFiltro != null ? _azulKlein : Colors.white,
                      ),
                    ),
                  ],

                  // Botón rápido para limpiar filtros si hay alguno activo
                  if (_hayFiltrosActivos) ...[
                    const SizedBox(width: 8),
                    ActionChip(
                      avatar: const Icon(Icons.filter_alt_off,
                          size: 16, color: Colors.red),
                      label: const Text(
                        'Limpiar',
                        style: TextStyle(
                            fontSize: 12.5,
                            color: Colors.red,
                            fontWeight: FontWeight.w600),
                      ),
                      onPressed: _limpiarTodosLosFiltros,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),

        // Barra sutil con contador de resultados + saludo/identificador del cliente
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 4, 18, 2),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  '$totalResultados ${totalResultados == 1 ? 'producto disponible' : 'productos disponibles'}',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: Colors.grey.shade600,
                  ),
                ),
              ),
              if (_nombreUsuario.isNotEmpty)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                  decoration: BoxDecoration(
                    color: _azulKlein.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.person_outline,
                          size: 14, color: _azulKlein),
                      const SizedBox(width: 4),
                      Text(
                        'Cliente: $_nombreUsuario',
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: _azulKlein,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final productosFiltrados = _productosFiltradosYOrdenados;

    return GestureDetector(
      onTap: () {
        _focusBuscador.unfocus();
        if (_mostrarSugerencias) {
          setState(() => _mostrarSugerencias = false);
        }
      },
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1100),
          child: _cargando
              ? const Center(child: CircularProgressIndicator())
              : Column(
                  children: [
                    _construirBuscadorPredictivo(),
                    _construirBarraFiltrosYOrden(productosFiltrados.length),
                    Expanded(
                      child: RefreshIndicator(
                        onRefresh: _cargarCatalogo,
                        child: productosFiltrados.isEmpty
                            ? ListView(
                                physics: const AlwaysScrollableScrollPhysics(),
                                children: [
                                  SizedBox(
                                    height: MediaQuery.of(context).size.height *
                                        0.42,
                                    child: Center(
                                      child: Padding(
                                        padding: const EdgeInsets.all(24),
                                        child: Column(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(Icons.search_off_rounded,
                                                size: 56,
                                                color: Colors.grey.shade400),
                                            const SizedBox(height: 10),
                                            const Text(
                                              'No encontramos productos con los filtros seleccionados.',
                                              textAlign: TextAlign.center,
                                              style: TextStyle(
                                                  fontSize: 15,
                                                  color: Colors.grey),
                                            ),
                                            if (_hayFiltrosActivos) ...[
                                              const SizedBox(height: 14),
                                              OutlinedButton.icon(
                                                onPressed:
                                                    _limpiarTodosLosFiltros,
                                                icon:
                                                    const Icon(Icons.clear_all),
                                                label: const Text(
                                                    'Ver todo el catálogo'),
                                              ),
                                            ],
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              )
                            : GridView.builder(
                                physics: const AlwaysScrollableScrollPhysics(),
                                padding:
                                    const EdgeInsets.fromLTRB(16, 8, 16, 84),
                                gridDelegate:
                                    const SliverGridDelegateWithMaxCrossAxisExtent(
                                  maxCrossAxisExtent: 260,
                                  childAspectRatio: 0.70,
                                  crossAxisSpacing: 14,
                                  mainAxisSpacing: 14,
                                ),
                                itemCount: productosFiltrados.length,
                                itemBuilder: (context, idx) {
                                  final prod = productosFiltrados[idx];
                                  final int prodId =
                                      (prod['id'] as num).toInt();
                                  final bool esFavorito =
                                      _idsFavoritos.contains(prodId);
                                  final fotos = _obtenerFotosOrdenadas(prod);
                                  final portada = fotos.isNotEmpty
                                      ? fotos.first['url_imagen'].toString()
                                      : '';

                                  return Card(
                                    clipBehavior: Clip.antiAlias,
                                    child: InkWell(
                                      onTap: () => _abrirDetalleProducto(prod),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.stretch,
                                        children: [
                                          Expanded(
                                            child: Stack(
                                              fit: StackFit.expand,
                                              children: [
                                                portada.isNotEmpty
                                                    ? Image.network(portada,
                                                        fit: BoxFit.cover)
                                                    : Container(
                                                        color: Colors
                                                            .grey.shade100,
                                                        child: const Icon(
                                                            Icons.image,
                                                            color: Colors.grey),
                                                      ),
                                                Positioned(
                                                  top: 8,
                                                  left: 8,
                                                  child: CircleAvatar(
                                                    backgroundColor: Colors
                                                        .white
                                                        .withValues(
                                                            alpha: 0.92),
                                                    radius: 18,
                                                    child: IconButton(
                                                      padding: EdgeInsets.zero,
                                                      icon: Icon(
                                                        esFavorito
                                                            ? Icons.favorite
                                                            : Icons
                                                                .favorite_border,
                                                        color: esFavorito
                                                            ? Colors.red
                                                            : Colors
                                                                .grey.shade700,
                                                        size: 20,
                                                      ),
                                                      tooltip: esFavorito
                                                          ? 'Quitar de favoritos'
                                                          : 'Guardar en favoritos',
                                                      onPressed: () =>
                                                          _alternarFavoritoProducto(
                                                              prodId),
                                                    ),
                                                  ),
                                                ),
                                                Positioned(
                                                  top: 8,
                                                  right: 8,
                                                  child: Container(
                                                    padding: const EdgeInsets
                                                        .symmetric(
                                                        horizontal: 8,
                                                        vertical: 4),
                                                    decoration: BoxDecoration(
                                                      color: Colors.black
                                                          .withValues(
                                                              alpha: 0.6),
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                              20),
                                                    ),
                                                    child: Text(
                                                      '${fotos.length} fotos',
                                                      style: const TextStyle(
                                                          color: Colors.white,
                                                          fontSize: 10,
                                                          fontWeight:
                                                              FontWeight.bold),
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                          Padding(
                                            padding: const EdgeInsets.all(12),
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  prod['nombre'].toString(),
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: GoogleFonts.poppins(
                                                    fontWeight: FontWeight.bold,
                                                    fontSize: 14.5,
                                                    color: Colors.black87,
                                                  ),
                                                ),
                                                const SizedBox(height: 2),
                                                Text(
                                                  '${prod['marcas']?['nombre'] ?? ''}',
                                                  style: const TextStyle(
                                                      fontSize: 11,
                                                      color: Colors.grey,
                                                      fontWeight:
                                                          FontWeight.w600),
                                                ),
                                                const SizedBox(height: 6),
                                                Text(
                                                  'Bs. ${prod['precio_base']}',
                                                  style: GoogleFonts.poppins(
                                                    color: _naranjaPapaya,
                                                    fontWeight: FontWeight.w900,
                                                    fontSize: 16,
                                                  ),
                                                ),
                                              ],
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
                ),
        ),
      ),
    );
  }
}