import 'dart:async';
import 'package:flutter/material.dart';
import '../../../nucleo/configuracion/configuracion_supabase.dart';
import '../../../nucleo/servicios/servicio_direcciones_osm.dart';
import '../servicios/servicio_perfil_favoritos.dart';

class PantallaMiPerfil extends StatefulWidget {
  const PantallaMiPerfil({super.key});

  @override
  State<PantallaMiPerfil> createState() => _PantallaMiPerfilState();
}

class _PantallaMiPerfilState extends State<PantallaMiPerfil> {
  final _servicio = ServicioPerfilFavoritos();
  final _servicioOsm = ServicioDireccionesOsm();
  final _formPerfilKey = GlobalKey<FormState>();

  final _primerNombreCtrl = TextEditingController();
  final _segundoNombreCtrl = TextEditingController();
  final _apellidoPatCtrl = TextEditingController();
  final _apellidoMatCtrl = TextEditingController();
  final _telefonoCtrl = TextEditingController();

  bool _cargando = true;
  bool _guardandoPerfil = false;
  List<FilaPerfilDB> _direcciones = [];

  @override
  void initState() {
    super.initState();
    _cargarTodo();
  }

  @override
  void dispose() {
    _primerNombreCtrl.dispose();
    _segundoNombreCtrl.dispose();
    _apellidoPatCtrl.dispose();
    _apellidoMatCtrl.dispose();
    _telefonoCtrl.dispose();
    super.dispose();
  }

  Future<void> _cargarTodo() async {
    setState(() => _cargando = true);
    try {
      final perfil = await _servicio.obtenerMiPerfil();
      final dirs = await _servicio.listarMisDirecciones();
      if (!mounted) return;
      if (perfil != null) {
        _primerNombreCtrl.text = perfil['primer_nombre']?.toString() ?? '';
        _segundoNombreCtrl.text = perfil['segundo_nombre']?.toString() ?? '';
        _apellidoPatCtrl.text = perfil['apellido_paterno']?.toString() ?? '';
        _apellidoMatCtrl.text = perfil['apellido_materno']?.toString() ?? '';
        _telefonoCtrl.text = perfil['telefono']?.toString() ?? '';
      }
      setState(() {
        _direcciones = dirs;
        _cargando = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _cargando = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error al cargar perfil: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  Future<void> _guardarDatosPersonales() async {
    if (!_formPerfilKey.currentState!.validate()) return;
    setState(() => _guardandoPerfil = true);
    try {
      await _servicio.actualizarMiPerfil(
        primerNombre: _primerNombreCtrl.text,
        segundoNombre: _segundoNombreCtrl.text,
        apellidoPaterno: _apellidoPatCtrl.text,
        apellidoMaterno: _apellidoMatCtrl.text,
        telefono: _telefonoCtrl.text,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Datos personales actualizados correctamente.'),
          backgroundColor: Colors.green,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error al guardar perfil: $e'),
          backgroundColor: Colors.red,
        ),
      );
    } finally {
      if (mounted) setState(() => _guardandoPerfil = false);
    }
  }

  Future<void> _abrirDialogoNuevaDireccion() async {
    const Color azulKlein = Color(0xFF0033AA);
    const Color naranjaPapaya = Color(0xFFFF7711);

    final formDirKey = GlobalKey<FormState>();
    String ciudadElegida = 'El Alto';
    final buscadorOsmCtrl = TextEditingController();
    final zonaCtrl = TextEditingController();
    final calleCtrl = TextEditingController();
    final refCtrl = TextEditingController();
    bool esPrincipal = _direcciones.isEmpty;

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

    final guardada = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          void consultarOsm(String texto) {
            debounce?.cancel();
            if (texto.trim().length < 3) {
              setModalState(() {
                sugerencias = [];
                buscandoOsm = false;
                mensajeEstadoOsm = null;
              });
              return;
            }
            setModalState(() {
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
                setModalState(() {
                  sugerencias = res;
                  buscandoOsm = false;
                  mensajeEstadoOsm = res.isEmpty
                      ? 'No se encontraron lugares con "$texto". Prueba con una avenida o plaza cercana.'
                      : null;
                });
              } catch (e) {
                if (!ctx.mounted) return;
                setModalState(() {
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
                Icon(Icons.add_location_alt, color: azulKlein, size: 22),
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
                child: Form(
                  key: formDirKey,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // BUSCADOR INTELIGENTE OPENSTREETMAP BOLIVIA
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: azulKlein.withValues(alpha: 0.05),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                              color: azulKlein.withValues(alpha: 0.18)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Row(
                              children: [
                                Icon(Icons.travel_explore,
                                    size: 16, color: naranjaPapaya),
                                SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    'Buscar dirección en Bolivia (OpenStreetMap)',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold,
                                      color: azulKlein,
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
                                              setModalState(() {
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
                                constraints:
                                    const BoxConstraints(maxHeight: 150),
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
                                          color: naranjaPapaya, size: 20),
                                      title: Text(
                                        sug.etiquetaCompleta,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(fontSize: 12),
                                      ),
                                      onTap: () {
                                        setModalState(() {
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
                            .map((c) =>
                                DropdownMenuItem(value: c, child: Text(c)))
                            .toList(),
                        onChanged: (val) {
                          if (val != null) {
                            setModalState(() => ciudadElegida = val);
                          }
                        },
                      ),
                      const SizedBox(height: 10),
                      TextFormField(
                        controller: zonaCtrl,
                        scrollPadding: const EdgeInsets.only(bottom: 140),
                        decoration: const InputDecoration(
                          labelText: 'Zona / Barrio *',
                          hintText: 'Ej. Ciudad Satélite / Sopocachi',
                          isDense: true,
                        ),
                        validator: (v) => (v == null || v.trim().isEmpty)
                            ? 'Obligatorio'
                            : null,
                      ),
                      const SizedBox(height: 10),
                      TextFormField(
                        controller: calleCtrl,
                        scrollPadding: const EdgeInsets.only(bottom: 140),
                        decoration: const InputDecoration(
                          labelText: 'Calle y Número *',
                          hintText: 'Ej. Av. Alfredo Sanjinés #450',
                          isDense: true,
                        ),
                        validator: (v) => (v == null || v.trim().isEmpty)
                            ? 'Obligatorio'
                            : null,
                      ),
                      const SizedBox(height: 10),
                      TextFormField(
                        controller: refCtrl,
                        scrollPadding: const EdgeInsets.only(bottom: 140),
                        decoration: const InputDecoration(
                          labelText: 'Referencia (opcional)',
                          hintText: 'Ej. Frente a la plaza / Portón azul',
                          isDense: true,
                        ),
                      ),
                      const SizedBox(height: 6),
                      CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                        value: esPrincipal,
                        title:
                            const Text('Establecer como dirección principal'),
                        onChanged: (val) =>
                            setModalState(() => esPrincipal = val ?? false),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () {
                  debounce?.cancel();
                  Navigator.pop(ctx, false);
                },
                child: const Text('Cancelar'),
              ),
              FilledButton(
                onPressed: () async {
                  if (!formDirKey.currentState!.validate()) return;
                  debounce?.cancel();
                  try {
                    await _servicio.agregarDireccion(
                      ciudad: ciudadElegida,
                      zonaBarrio: zonaCtrl.text,
                      calleNumero: calleCtrl.text,
                      referencia: refCtrl.text,
                      esPrincipal: esPrincipal,
                    );
                    if (ctx.mounted) Navigator.pop(ctx, true);
                  } catch (e) {
                    if (ctx.mounted) {
                      ScaffoldMessenger.of(ctx).showSnackBar(
                        SnackBar(
                          content: Text('Error: $e'),
                          backgroundColor: Colors.red,
                        ),
                      );
                    }
                  }
                },
                child: const Text('Guardar'),
              ),
            ],
          );
        },
      ),
    );

    debounce?.cancel();

    if (guardada == true) {
      await _cargarTodo();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Dirección agregada correctamente.'),
            backgroundColor: Colors.green,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    const Color azulKlein = Color(0xFF0033AA);
    final correoActual =
        ConfiguracionSupabase.cliente.auth.currentUser?.email ?? '';

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 820),
        child: _cargando
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 84),
                children: [
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Form(
                        key: _formPerfilKey,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const CircleAvatar(
                                  backgroundColor: azulKlein,
                                  foregroundColor: Colors.white,
                                  child: Icon(Icons.person),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      const Text(
                                        'Información Personal',
                                        style: TextStyle(
                                          fontSize: 18,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                      Text(
                                        correoActual,
                                        style: TextStyle(
                                          color: Colors.grey.shade600,
                                          fontSize: 13,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const Divider(height: 24),
                            Row(
                              children: [
                                Expanded(
                                  child: TextFormField(
                                    controller: _primerNombreCtrl,
                                    decoration: const InputDecoration(
                                      labelText: 'Primer Nombre *',
                                    ),
                                    validator: (v) =>
                                        (v == null || v.trim().isEmpty)
                                            ? 'Obligatorio'
                                            : null,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: TextFormField(
                                    controller: _segundoNombreCtrl,
                                    decoration: const InputDecoration(
                                      labelText: 'Segundo Nombre',
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                Expanded(
                                  child: TextFormField(
                                    controller: _apellidoPatCtrl,
                                    decoration: const InputDecoration(
                                      labelText: 'Apellido Paterno *',
                                    ),
                                    validator: (v) =>
                                        (v == null || v.trim().isEmpty)
                                            ? 'Obligatorio'
                                            : null,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: TextFormField(
                                    controller: _apellidoMatCtrl,
                                    decoration: const InputDecoration(
                                      labelText: 'Apellido Materno',
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            TextFormField(
                              controller: _telefonoCtrl,
                              keyboardType: TextInputType.phone,
                              decoration: const InputDecoration(
                                labelText: 'Teléfono / Celular (WhatsApp)',
                                hintText: 'Ej. 73032125',
                                prefixIcon: Icon(Icons.phone_android),
                              ),
                            ),
                            const SizedBox(height: 16),
                            Align(
                              alignment: Alignment.centerRight,
                              child: FilledButton.icon(
                                onPressed: _guardandoPerfil
                                    ? null
                                    : _guardarDatosPersonales,
                                icon: const Icon(Icons.save),
                                label: Text(_guardandoPerfil
                                    ? 'Guardando...'
                                    : 'Guardar Cambios'),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Mis Direcciones de Entrega',
                          style: TextStyle(
                              fontSize: 17, fontWeight: FontWeight.bold),
                        ),
                      ),
                      FilledButton.tonalIcon(
                        onPressed: _abrirDialogoNuevaDireccion,
                        icon: const Icon(Icons.add_location_alt, size: 19),
                        label: const Text('Nueva'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  if (_direcciones.isEmpty)
                    const Card(
                      child: Padding(
                        padding: EdgeInsets.all(16),
                        child: Text(
                            'Aún no tienes direcciones guardadas. Agrega una para agilizar tus compras.'),
                      ),
                    )
                  else
                    ..._direcciones.map((dir) {
                      final int dirId = (dir['id'] as num).toInt();
                      final bool principal = dir['es_principal'] == true;
                      return Card(
                        margin: const EdgeInsets.only(bottom: 10),
                        child: ListTile(
                          leading: Icon(
                            principal
                                ? Icons.home_filled
                                : Icons.location_on_outlined,
                            color: principal ? azulKlein : Colors.grey,
                            size: 30,
                          ),
                          title: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  '${dir['ciudad']} — Zona ${dir['zona_barrio']}',
                                  style: const TextStyle(
                                      fontWeight: FontWeight.bold),
                                ),
                              ),
                              if (principal)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 8, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: azulKlein.withValues(alpha: 0.1),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: const Text(
                                    'Principal',
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: azulKlein,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          subtitle: Text(
                            '${dir['calle_numero']}'
                            '${(dir['referencia'] != null && dir['referencia'].toString().isNotEmpty) ? ' (${dir['referencia']})' : ''}',
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (!principal)
                                IconButton(
                                  icon: const Icon(Icons.star_border,
                                      color: azulKlein),
                                  tooltip: 'Marcar como principal',
                                  onPressed: () async {
                                    await _servicio
                                        .marcarDireccionPrincipal(dirId);
                                    await _cargarTodo();
                                  },
                                ),
                              IconButton(
                                icon: const Icon(Icons.delete_outline,
                                    color: Colors.red),
                                tooltip: 'Eliminar dirección',
                                onPressed: () async {
                                  final confirmar = await showDialog<bool>(
                                    context: context,
                                    builder: (ctx) => AlertDialog(
                                      title: const Text('Quitar Dirección'),
                                      content: const Text(
                                        '¿Deseas quitar esta dirección de tu lista? Tus pedidos anteriores conservarán su historial.',
                                      ),
                                      actions: [
                                        TextButton(
                                          onPressed: () =>
                                              Navigator.pop(ctx, false),
                                          child: const Text('Cancelar'),
                                        ),
                                        FilledButton(
                                          style: FilledButton.styleFrom(
                                              backgroundColor: Colors.red),
                                          onPressed: () =>
                                              Navigator.pop(ctx, true),
                                          child: const Text('Quitar'),
                                        ),
                                      ],
                                    ),
                                  );
                                  if (confirmar != true) return;

                                  try {
                                    await _servicio.eliminarDireccion(dirId);
                                    await _cargarTodo();
                                    if (!mounted) return;
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(
                                        content: Text(
                                            'Dirección quitada de tu lista.'),
                                        backgroundColor: Colors.green,
                                      ),
                                    );
                                  } catch (e) {
                                    if (!mounted) return;
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text(
                                            'No se pudo quitar la dirección: $e'),
                                        backgroundColor: Colors.red,
                                      ),
                                    );
                                  }
                                },
                              ),
                            ],
                          ),
                        ),
                      );
                    }),
                ],
              ),
      ),
    );
  }
}