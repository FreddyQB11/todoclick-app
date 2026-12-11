import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../servicios/servicio_admin_productos.dart';

class PantallaNuevoProducto extends StatefulWidget {
  const PantallaNuevoProducto({super.key});

  @override
  State<PantallaNuevoProducto> createState() => _PantallaNuevoProductoState();
}

class _PantallaNuevoProductoState extends State<PantallaNuevoProducto> {
  final _claveForm = GlobalKey<FormState>();
  final _servicio = ServicioAdminProductos();
  final _selectorImagen = ImagePicker();

  static const Color _azulKlein = Color(0xFF0033AA);
  static const Color _naranjaPapaya = Color(0xFFFF7711);

  final _nombreCtrl = TextEditingController();
  final _descripcionCtrl = TextEditingController();
  final _precioBaseCtrl = TextEditingController();

  // Controladores para variantes individuales y generador rápido
  bool _tieneVariantes = false;
  final _stockUnicoCtrl = TextEditingController(text: '10');
  final _tallaCtrl = TextEditingController();
  final _colorCtrl = TextEditingController();
  final _precioExtraCtrl = TextEditingController(text: '0');
  final _stockVarianteCtrl = TextEditingController(text: '2');
  final List<FilaDB> _listaVariantes = [];

  // Chips de selección múltiple rápida
  static const List<String> _tallasRapidas = ['XS', 'S', 'M', 'L', 'XL', 'XXL'];
  static const List<String> _coloresRapidos = [
    'Negro',
    'Blanco',
    'Azul',
    'Café',
    'Plomo',
    'Rojo',
    'Verde',
    'Beige',
  ];
  final Set<String> _tallasSeleccionadas = {};
  final Set<String> _coloresSeleccionados = {};

  // Catálogos y fotografías
  List<FilaDB> _categorias = [];
  List<FilaDB> _marcas = [];
  int? _categoriaSeleccionada;
  int? _marcaSeleccionada;

  final List<XFile> _imagenesSeleccionadas = [];
  final List<Uint8List> _previsualizaciones = [];
  bool _guardando = false;
  bool _cargandoCatalogos = true;

  @override
  void initState() {
    super.initState();
    _cargarDatosIniciales();
  }

  @override
  void dispose() {
    _nombreCtrl.dispose();
    _descripcionCtrl.dispose();
    _precioBaseCtrl.dispose();
    _stockUnicoCtrl.dispose();
    _tallaCtrl.dispose();
    _colorCtrl.dispose();
    _precioExtraCtrl.dispose();
    _stockVarianteCtrl.dispose();
    super.dispose();
  }

  Future<void> _cargarDatosIniciales() async {
    try {
      final cats = await _servicio.obtenerCategorias();
      final mrcs = await _servicio.obtenerMarcas();
      if (!mounted) return;
      setState(() {
        _categorias = cats;
        _marcas = mrcs;
        if (_categorias.isNotEmpty) {
          _categoriaSeleccionada = _categorias.first['id'] as int;
        }
        if (_marcas.isNotEmpty) {
          _marcaSeleccionada = _marcas.first['id'] as int;
        }
        _cargandoCatalogos = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _cargandoCatalogos = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error cargando catálogos: $e')),
      );
    }
  }

  Future<void> _seleccionarFotos() async {
    try {
      final List<XFile> elegidas = await _selectorImagen.pickMultiImage(
        imageQuality: 85,
      );
      if (elegidas.isEmpty) return;

      for (final img in elegidas) {
        final bytes = await img.readAsBytes();
        _imagenesSeleccionadas.add(img);
        _previsualizaciones.add(bytes);
      }
      if (!mounted) return;
      setState(() {});
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('No se pudieron abrir las fotos: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  void _quitarFoto(int indice) {
    setState(() {
      _imagenesSeleccionadas.removeAt(indice);
      _previsualizaciones.removeAt(indice);
    });
  }

  void _insertarOActualizarVariante({
    required String talla,
    required String color,
    required int stock,
    required double extra,
  }) {
    final idxExistente = _listaVariantes.indexWhere(
      (v) =>
          (v['talla']?.toString().toLowerCase() ?? '') ==
              talla.toLowerCase() &&
          (v['color']?.toString().toLowerCase() ?? '') ==
              color.toLowerCase(),
    );

    if (idxExistente >= 0) {
      _listaVariantes[idxExistente]['stock'] = stock;
      _listaVariantes[idxExistente]['precio_extra'] = extra;
    } else {
      _listaVariantes.add({
        'talla': talla,
        'color': color,
        'precio_extra': extra,
        'stock': stock,
      });
    }
  }

  void _generarCombinacionesRapidas() {
    final stock = int.tryParse(_stockVarianteCtrl.text.trim()) ?? 0;
    final extra = double.tryParse(_precioExtraCtrl.text.trim()) ?? 0.0;

    if (_tallasSeleccionadas.isEmpty && _coloresSeleccionados.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
              'Marca al menos una talla o un color arriba antes de generar.'),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }
    if (stock <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('El stock por combinación debe ser mayor a 0.')),
      );
      return;
    }

    final tallas =
        _tallasSeleccionadas.isEmpty ? [''] : _tallasSeleccionadas.toList();
    final colores =
        _coloresSeleccionados.isEmpty ? [''] : _coloresSeleccionados.toList();

    int creadas = 0;
    setState(() {
      for (final t in tallas) {
        for (final c in colores) {
          _insertarOActualizarVariante(
            talla: t,
            color: c,
            stock: stock,
            extra: extra,
          );
          creadas++;
        }
      }
      _tallasSeleccionadas.clear();
      _coloresSeleccionados.clear();
    });

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
            'Se generaron $creadas combinaciones individuales con $stock unid. cada una.'),
        backgroundColor: Colors.green.shade700,
      ),
    );
  }

  void _agregarVarianteIndividual() {
    final talla = _tallaCtrl.text.trim();
    final color = _colorCtrl.text.trim();
    final stock = int.tryParse(_stockVarianteCtrl.text.trim()) ?? 0;
    final extra = double.tryParse(_precioExtraCtrl.text.trim()) ?? 0.0;

    if (talla.isEmpty && color.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Ingresa una talla o un color.')),
      );
      return;
    }
    if (talla.contains(',') || color.contains(',')) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
              'Registra una sola talla y un solo color por fila para controlar su stock individual.'),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }
    if (stock <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('El stock de la variante debe ser mayor a 0.')),
      );
      return;
    }

    setState(() {
      _insertarOActualizarVariante(
        talla: talla,
        color: color,
        stock: stock,
        extra: extra,
      );
      _tallaCtrl.clear();
      _colorCtrl.clear();
    });
  }

  Future<void> _editarStockFilaVariante(int indice) async {
    final v = _listaVariantes[indice];
    final ctrlStock = TextEditingController(text: v['stock'].toString());
    final ctrlExtra =
        TextEditingController(text: v['precio_extra'].toString());

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          'Ajustar ${v['talla'] ?? ''} ${v['color'] ?? ''}'.trim(),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: ctrlStock,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Stock disponible (unid.)',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: ctrlExtra,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                labelText: 'Precio extra (Bs.)',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Aplicar'),
          ),
        ],
      ),
    );

    if (ok == true) {
      final nuevoStock = int.tryParse(ctrlStock.text.trim()) ?? 0;
      final nuevoExtra = double.tryParse(ctrlExtra.text.trim()) ?? 0.0;
      if (nuevoStock > 0) {
        setState(() {
          _listaVariantes[indice]['stock'] = nuevoStock;
          _listaVariantes[indice]['precio_extra'] = nuevoExtra;
        });
      }
    }
  }

  Future<void> _dialogoNuevaMarca() async {
    final ctrlMarca = TextEditingController();
    final nombreNuevo = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Nueva Marca'),
        content: TextField(
          controller: ctrlMarca,
          decoration: const InputDecoration(
            labelText: 'Nombre (ej. Samsung, Oster, Casio)',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, ctrlMarca.text.trim()),
            child: const Text('Guardar'),
          ),
        ],
      ),
    );

    if (nombreNuevo != null && nombreNuevo.isNotEmpty) {
      try {
        final nuevoId = await _servicio.crearMarca(nombreNuevo);
        final mrcs = await _servicio.obtenerMarcas();
        setState(() {
          _marcas = mrcs;
          _marcaSeleccionada = nuevoId;
        });
      } catch (e) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('No se pudo crear la marca: $e')),
        );
      }
    }
  }

  Future<void> _guardarProducto() async {
    if (!_claveForm.currentState!.validate()) return;

    if (_imagenesSeleccionadas.length < 4) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Faltan fotos: llevas ${_imagenesSeleccionadas.length} de 4 mínimas requeridas.',
          ),
          backgroundColor: Colors.orange.shade800,
        ),
      );
      return;
    }

    final List<FilaDB> variantesAEnviar;
    if (_tieneVariantes) {
      if (_listaVariantes.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content:
                Text('Genera o añade al menos una talla/color a la lista.'),
            backgroundColor: Colors.orange,
          ),
        );
        return;
      }
      variantesAEnviar = _listaVariantes;
    } else {
      final stockUnico = int.tryParse(_stockUnicoCtrl.text.trim()) ?? 0;
      if (stockUnico <= 0) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('El stock inicial debe ser mayor a 0.')),
        );
        return;
      }
      variantesAEnviar = [
        {
          'talla': null,
          'color': null,
          'precio_extra': 0.0,
          'stock': stockUnico,
        }
      ];
    }

    setState(() => _guardando = true);
    try {
      await _servicio.registrarProductoCompleto(
        categoriaId: _categoriaSeleccionada!,
        marcaId: _marcaSeleccionada!,
        nombre: _nombreCtrl.text,
        descripcion: _descripcionCtrl.text,
        precioBase: double.parse(_precioBaseCtrl.text.trim()),
        variantes: variantesAEnviar,
        imagenes: _imagenesSeleccionadas,
      );

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('¡Producto publicado con sus tallas, colores y fotos!'),
          backgroundColor: Colors.green,
        ),
      );
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text('Error al guardar: $e'), backgroundColor: Colors.red),
      );
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_cargandoCatalogos) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    final int stockTotalVariantes = _listaVariantes.fold<int>(
      0,
      (sum, v) => sum + ((v['stock'] as num?)?.toInt() ?? 0),
    );

    return Scaffold(
      appBar: AppBar(
        title: const Text('Publicar Nuevo Producto'),
        backgroundColor: _azulKlein,
        foregroundColor: Colors.white,
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
              child: Form(
                key: _claveForm,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // --- SECCIÓN 1: FOTOGRAFÍAS (MÍNIMO 4) ---
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Fotografías (${_imagenesSeleccionadas.length}/4 mín.)',
                            style: const TextStyle(
                                fontSize: 16, fontWeight: FontWeight.bold),
                          ),
                        ),
                        const SizedBox(width: 8),
                        FilledButton.icon(
                          style: FilledButton.styleFrom(
                            backgroundColor: _naranjaPapaya,
                            padding: const EdgeInsets.symmetric(
                                horizontal: 14, vertical: 10),
                          ),
                          onPressed: _seleccionarFotos,
                          icon: const Icon(Icons.add_photo_alternate, size: 19),
                          label: const Text('Subir fotos'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    if (_previsualizaciones.isEmpty)
                      InkWell(
                        onTap: _seleccionarFotos,
                        borderRadius: BorderRadius.circular(12),
                        child: Container(
                          height: 130,
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          decoration: BoxDecoration(
                            border: Border.all(
                                color: _azulKlein.withValues(alpha: 0.45),
                                width: 1.4),
                            borderRadius: BorderRadius.circular(12),
                            color: _azulKlein.withValues(alpha: 0.04),
                          ),
                          child: const Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.add_a_photo_outlined,
                                  size: 32, color: _azulKlein),
                              SizedBox(height: 8),
                              Text(
                                'Toca aquí para seleccionar al menos 4 fotos.\nLa primera foto será la portada principal.',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                    color: Colors.black87, fontSize: 13),
                              ),
                            ],
                          ),
                        ),
                      )
                    else
                      SizedBox(
                        height: 130,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount: _previsualizaciones.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(width: 10),
                          itemBuilder: (context, idx) {
                            return Stack(
                              children: [
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(8),
                                  child: Image.memory(
                                    _previsualizaciones[idx],
                                    width: 120,
                                    height: 120,
                                    fit: BoxFit.cover,
                                  ),
                                ),
                                if (idx == 0)
                                  Positioned(
                                    bottom: 4,
                                    left: 4,
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 6, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: _azulKlein,
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                      child: const Text(
                                        'PORTADA',
                                        style: TextStyle(
                                            color: Colors.white,
                                            fontSize: 10,
                                            fontWeight: FontWeight.bold),
                                      ),
                                    ),
                                  ),
                                Positioned(
                                  top: 2,
                                  right: 2,
                                  child: CircleAvatar(
                                    radius: 13,
                                    backgroundColor: Colors.black54,
                                    child: IconButton(
                                      padding: EdgeInsets.zero,
                                      icon: const Icon(Icons.close,
                                          size: 15, color: Colors.white),
                                      onPressed: () => _quitarFoto(idx),
                                    ),
                                  ),
                                ),
                              ],
                            );
                          },
                        ),
                      ),
                    const SizedBox(height: 20),

                    // --- SECCIÓN 2: DATOS GENERALES ---
                    DropdownButtonFormField<int>(
                      value: _categoriaSeleccionada,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Categoría *',
                        border: OutlineInputBorder(),
                      ),
                      items: _categorias
                          .map((c) => DropdownMenuItem<int>(
                                value: c['id'] as int,
                                child: Text(c['nombre'].toString()),
                              ))
                          .toList(),
                      onChanged: (v) =>
                          setState(() => _categoriaSeleccionada = v),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: DropdownButtonFormField<int>(
                            value: _marcaSeleccionada,
                            isExpanded: true,
                            decoration: const InputDecoration(
                              labelText: 'Marca',
                              border: OutlineInputBorder(),
                            ),
                            items: _marcas
                                .map((m) => DropdownMenuItem<int>(
                                      value: m['id'] as int,
                                      child: Text(m['nombre'].toString()),
                                    ))
                                .toList(),
                            onChanged: (v) =>
                                setState(() => _marcaSeleccionada = v),
                          ),
                        ),
                        const SizedBox(width: 8),
                        IconButton.filledTonal(
                          onPressed: _dialogoNuevaMarca,
                          icon: const Icon(Icons.add),
                          tooltip: 'Crear nueva marca',
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _nombreCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Nombre del producto *',
                        border: OutlineInputBorder(),
                      ),
                      validator: (v) =>
                          (v == null || v.trim().isEmpty) ? 'Requerido' : null,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _descripcionCtrl,
                      maxLines: 3,
                      decoration: const InputDecoration(
                        labelText: 'Descripción y especificaciones',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _precioBaseCtrl,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(
                        labelText: 'Precio base (Bs.) *',
                        prefixIcon: Icon(Icons.attach_money),
                        border: OutlineInputBorder(),
                      ),
                      validator: (v) {
                        final num = double.tryParse(v?.trim() ?? '');
                        if (num == null || num < 0) return 'Precio inválido';
                        return null;
                      },
                    ),
                    const SizedBox(height: 20),

                    // --- SECCIÓN 3: INVENTARIO Y VARIANTES ---
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text(
                        '¿Tiene tallas o colores? (Ideal para ropa o relojes)',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                      subtitle: const Text(
                          'Actívalo para controlar stock individual por cada talla y color.'),
                      value: _tieneVariantes,
                      onChanged: (val) => setState(() => _tieneVariantes = val),
                    ),
                    const SizedBox(height: 8),

                    if (!_tieneVariantes)
                      TextFormField(
                        controller: _stockUnicoCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Stock disponible (unidades) *',
                          prefixIcon: Icon(Icons.inventory_2_outlined),
                          border: OutlineInputBorder(),
                        ),
                      )
                    else ...[
                      Card(
                        elevation: 1,
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                '1. Generador rápido por tallas y colores',
                                style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    color: _azulKlein,
                                    fontSize: 14),
                              ),
                              const SizedBox(height: 4),
                              const Text(
                                'Marca las tallas y colores que tienes; se creará cada combinación por separado:',
                                style: TextStyle(
                                    fontSize: 12, color: Colors.black54),
                              ),
                              const SizedBox(height: 10),
                              const Text('Tallas:',
                                  style: TextStyle(
                                      fontWeight: FontWeight.w600,
                                      fontSize: 12.5)),
                              const SizedBox(height: 4),
                              Wrap(
                                spacing: 6,
                                runSpacing: 4,
                                children: _tallasRapidas.map((t) {
                                  final sel = _tallasSeleccionadas.contains(t);
                                  return FilterChip(
                                    label: Text(t),
                                    selected: sel,
                                    selectedColor:
                                        _azulKlein.withValues(alpha: 0.18),
                                    onSelected: (v) {
                                      setState(() {
                                        if (v) {
                                          _tallasSeleccionadas.add(t);
                                        } else {
                                          _tallasSeleccionadas.remove(t);
                                        }
                                      });
                                    },
                                  );
                                }).toList(),
                              ),
                              const SizedBox(height: 10),
                              const Text('Colores:',
                                  style: TextStyle(
                                      fontWeight: FontWeight.w600,
                                      fontSize: 12.5)),
                              const SizedBox(height: 4),
                              Wrap(
                                spacing: 6,
                                runSpacing: 4,
                                children: _coloresRapidos.map((c) {
                                  final sel = _coloresSeleccionados.contains(c);
                                  return FilterChip(
                                    label: Text(c),
                                    selected: sel,
                                    selectedColor:
                                        _naranjaPapaya.withValues(alpha: 0.22),
                                    onSelected: (v) {
                                      setState(() {
                                        if (v) {
                                          _coloresSeleccionados.add(c);
                                        } else {
                                          _coloresSeleccionados.remove(c);
                                        }
                                      });
                                    },
                                  );
                                }).toList(),
                              ),
                              const SizedBox(height: 12),
                              Row(
                                children: [
                                  Expanded(
                                    child: TextField(
                                      controller: _stockVarianteCtrl,
                                      keyboardType: TextInputType.number,
                                      decoration: const InputDecoration(
                                        labelText: 'Stock c/u *',
                                        border: OutlineInputBorder(),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: TextField(
                                      controller: _precioExtraCtrl,
                                      keyboardType:
                                          const TextInputType.numberWithOptions(
                                              decimal: true),
                                      decoration: const InputDecoration(
                                        labelText: 'Extra Bs.',
                                        border: OutlineInputBorder(),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              SizedBox(
                                width: double.infinity,
                                child: FilledButton.icon(
                                  style: FilledButton.styleFrom(
                                    backgroundColor: _naranjaPapaya,
                                  ),
                                  onPressed: _generarCombinacionesRapidas,
                                  icon: const Icon(Icons.auto_awesome),
                                  label: const Text(
                                      'Generar combinaciones seleccionadas'),
                                ),
                              ),
                              const Divider(height: 26),
                              const Text(
                                '2. O añadir una combinación personalizada:',
                                style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 13),
                              ),
                              const SizedBox(height: 8),
                              Row(
                                children: [
                                  Expanded(
                                    child: TextField(
                                      controller: _tallaCtrl,
                                      decoration: const InputDecoration(
                                        labelText: 'Talla (ej. 38)',
                                        border: OutlineInputBorder(),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: TextField(
                                      controller: _colorCtrl,
                                      decoration: const InputDecoration(
                                        labelText: 'Color (ej. Vino)',
                                        border: OutlineInputBorder(),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  FilledButton.tonalIcon(
                                    onPressed: _agregarVarianteIndividual,
                                    icon: const Icon(Icons.add),
                                    label: const Text('Añadir'),
                                  ),
                                ],
                              ),
                              if (_listaVariantes.isNotEmpty) ...[
                                const Divider(height: 24),
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(
                                      'Inventario por variante (${_listaVariantes.length})',
                                      style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                          color: _azulKlein),
                                    ),
                                    Text(
                                      'Total: $stockTotalVariantes unid.',
                                      style: const TextStyle(
                                          fontWeight: FontWeight.bold),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                ..._listaVariantes.asMap().entries.map((entry) {
                                  final i = entry.key;
                                  final v = entry.value;
                                  final t = (v['talla'] ?? '').toString();
                                  final c = (v['color'] ?? '').toString();
                                  return ListTile(
                                    dense: true,
                                    contentPadding: EdgeInsets.zero,
                                    title: Text(
                                      'Talla: ${t.isEmpty ? '-' : t}  •  Color: ${c.isEmpty ? '-' : c}',
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w600),
                                    ),
                                    subtitle: Text(
                                      'Stock: ${v['stock']} unid.  |  Extra: +${v['precio_extra']} Bs.',
                                    ),
                                    trailing: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        IconButton(
                                          icon: const Icon(Icons.edit_outlined,
                                              color: _azulKlein, size: 20),
                                          tooltip: 'Ajustar stock',
                                          onPressed: () =>
                                              _editarStockFilaVariante(i),
                                        ),
                                        IconButton(
                                          icon: const Icon(Icons.delete_outline,
                                              color: Colors.red, size: 20),
                                          tooltip: 'Quitar variante',
                                          onPressed: () => setState(() =>
                                              _listaVariantes.removeAt(i)),
                                        ),
                                      ],
                                    ),
                                  );
                                }),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ],

                    const SizedBox(height: 28),
                    FilledButton.icon(
                      onPressed: _guardando ? null : _guardarProducto,
                      style: FilledButton.styleFrom(
                        backgroundColor: _azulKlein,
                        padding: const EdgeInsets.symmetric(vertical: 16),
                      ),
                      icon: _guardando
                          ? const SizedBox(
                              height: 20,
                              width: 20,
                              child: CircularProgressIndicator(
                                  strokeWidth: 2, color: Colors.white),
                            )
                          : const Icon(Icons.cloud_upload),
                      label: Text(
                        _guardando
                            ? 'Subiendo 4+ fotos y guardando...'
                            : 'Publicar Producto en TodoClick',
                        style: const TextStyle(
                            fontSize: 16, fontWeight: FontWeight.bold),
                      ),
                    ),
                    const SizedBox(height: 24),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}