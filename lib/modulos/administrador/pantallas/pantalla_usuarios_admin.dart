import 'package:flutter/material.dart';
import '../../../nucleo/configuracion/configuracion_supabase.dart';
import '../servicios/servicio_admin_usuarios.dart';

class PantallaUsuariosAdmin extends StatefulWidget {
  final bool incrustadoEnPanel;

  const PantallaUsuariosAdmin({
    super.key,
    this.incrustadoEnPanel = false,
  });

  @override
  State<PantallaUsuariosAdmin> createState() => _PantallaUsuariosAdminState();
}

class _PantallaUsuariosAdminState extends State<PantallaUsuariosAdmin> {
  final _servicio = ServicioAdminUsuarios();
  final _buscadorCtrl = TextEditingController();

  static const Color _azulKlein = Color(0xFF0033AA);
  static const Color _naranjaPapaya = Color(0xFFFF7711);

  List<FilaUsuarioDB> _usuarios = [];
  List<FilaUsuarioDB> _roles = [];
  String _filtroBusqueda = '';
  int? _filtroRolId;
  bool _cargando = true;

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
      final usrs = await _servicio.listarUsuarios();
      final rls = await _servicio.obtenerRoles();
      if (!mounted) return;
      setState(() {
        _usuarios = usrs;
        _roles = rls;
        _cargando = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _cargando = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error al cargar usuarios: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  String _armarNombreCompleto(FilaUsuarioDB u) {
    final partes = [
      u['primer_nombre'],
      u['segundo_nombre'],
      u['apellido_paterno'],
      u['apellido_materno'],
    ].where((p) => p != null && p.toString().trim().isNotEmpty).toList();
    return partes.isEmpty ? 'Usuario sin nombre' : partes.join(' ');
  }

  // =========================================================================
  // CREATE: DIÁLOGO CREAR NUEVO USUARIO / CLIENTE
  // =========================================================================

  Future<void> _abrirDialogoCrearUsuario() async {
    final formKey = GlobalKey<FormState>();
    final emailCtrl = TextEditingController();
    final passCtrl = TextEditingController();
    final primerNomCtrl = TextEditingController();
    final segundoNomCtrl = TextEditingController();
    final apePatCtrl = TextEditingController();
    final apeMatCtrl = TextEditingController();
    final telCtrl = TextEditingController();
    int rolSeleccionado = 2;
    bool guardando = false;

    final creado = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Row(
            children: [
              Icon(Icons.person_add, color: _azulKlein),
              SizedBox(width: 8),
              Text('Nuevo Usuario / Cliente'),
            ],
          ),
          content: SizedBox(
            width: 460,
            child: SingleChildScrollView(
              child: Form(
                key: formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextFormField(
                      controller: emailCtrl,
                      keyboardType: TextInputType.emailAddress,
                      decoration: const InputDecoration(
                        labelText: 'Correo electrónico *',
                        prefixIcon: Icon(Icons.email_outlined),
                      ),
                      validator: (v) {
                        if (v == null || !v.contains('@')) {
                          return 'Ingresa un correo válido';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 10),
                    TextFormField(
                      controller: passCtrl,
                      obscureText: true,
                      decoration: const InputDecoration(
                        labelText: 'Contraseña inicial (mín. 6 caracteres) *',
                        prefixIcon: Icon(Icons.lock_outline),
                      ),
                      validator: (v) {
                        if (v == null || v.length < 6) {
                          return 'Mínimo 6 caracteres';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: TextFormField(
                            controller: primerNomCtrl,
                            decoration: const InputDecoration(
                                labelText: 'Primer Nombre *'),
                            validator: (v) => (v == null || v.trim().isEmpty)
                                ? 'Obligatorio'
                                : null,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextFormField(
                            controller: segundoNomCtrl,
                            decoration: const InputDecoration(
                                labelText: 'Segundo Nombre'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: TextFormField(
                            controller: apePatCtrl,
                            decoration: const InputDecoration(
                                labelText: 'Apellido Paterno *'),
                            validator: (v) => (v == null || v.trim().isEmpty)
                                ? 'Obligatorio'
                                : null,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextFormField(
                            controller: apeMatCtrl,
                            decoration: const InputDecoration(
                                labelText: 'Apellido Materno'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: TextFormField(
                            controller: telCtrl,
                            keyboardType: TextInputType.phone,
                            decoration: const InputDecoration(
                              labelText: 'Teléfono / WhatsApp',
                              prefixIcon: Icon(Icons.phone_android),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: DropdownButtonFormField<int>(
                            value: rolSeleccionado,
                            decoration: const InputDecoration(labelText: 'Rol'),
                            items: (_roles.isNotEmpty
                                    ? _roles
                                    : [
                                        {'id': 1, 'nombre': 'admin'},
                                        {'id': 2, 'nombre': 'cliente'},
                                      ])
                                .map((r) => DropdownMenuItem<int>(
                                      value: (r['id'] as num).toInt(),
                                      child: Text(r['nombre'].toString()),
                                    ))
                                .toList(),
                            onChanged: (v) {
                              if (v != null) {
                                setDialogState(() => rolSeleccionado = v);
                              }
                            },
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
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
                      if (!formKey.currentState!.validate()) return;
                      setDialogState(() => guardando = true);
                      try {
                        await _servicio.crearUsuarioAdmin(
                          email: emailCtrl.text,
                          password: passCtrl.text,
                          primerNombre: primerNomCtrl.text,
                          segundoNombre: segundoNomCtrl.text,
                          apellidoPaterno: apePatCtrl.text,
                          apellidoMaterno: apeMatCtrl.text,
                          telefono: telCtrl.text,
                          rolId: rolSeleccionado,
                        );
                        if (ctx.mounted) Navigator.pop(ctx, true);
                      } catch (e) {
                        setDialogState(() => guardando = false);
                        if (!mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text('Error al crear usuario: $e'),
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
                  : const Text('Crear Usuario'),
            ),
          ],
        ),
      ),
    );

    if (creado == true) {
      await _cargarTodo();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Usuario registrado correctamente'),
          backgroundColor: Colors.green,
        ),
      );
    }
  }

  // =========================================================================
  // UPDATE: DIÁLOGO EDITAR DATOS DE USUARIO / CLIENTE
  // =========================================================================

  Future<void> _abrirDialogoEditarUsuario(FilaUsuarioDB usr) async {
    final miId = ConfiguracionSupabase.cliente.auth.currentUser?.id;
    final String uid = usr['id'].toString();
    final bool esMiCuenta = uid == miId;

    final formKey = GlobalKey<FormState>();
    final primerNomCtrl =
        TextEditingController(text: usr['primer_nombre']?.toString() ?? '');
    final segundoNomCtrl =
        TextEditingController(text: usr['segundo_nombre']?.toString() ?? '');
    final apePatCtrl =
        TextEditingController(text: usr['apellido_paterno']?.toString() ?? '');
    final apeMatCtrl =
        TextEditingController(text: usr['apellido_materno']?.toString() ?? '');
    final telCtrl =
        TextEditingController(text: usr['telefono']?.toString() ?? '');
    int rolSeleccionado = (usr['rol_id'] as num?)?.toInt() ?? 2;
    bool guardando = false;

    final actualizado = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Row(
            children: [
              Icon(Icons.edit_note, color: _azulKlein),
              SizedBox(width: 8),
              Text('Editar Datos del Usuario'),
            ],
          ),
          content: SizedBox(
            width: 460,
            child: SingleChildScrollView(
              child: Form(
                key: formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Correo: ${usr['email'] ?? 'N/A'}',
                      style: TextStyle(
                        fontSize: 13,
                        color: Colors.grey.shade700,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: TextFormField(
                            controller: primerNomCtrl,
                            decoration: const InputDecoration(
                                labelText: 'Primer Nombre *'),
                            validator: (v) => (v == null || v.trim().isEmpty)
                                ? 'Obligatorio'
                                : null,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextFormField(
                            controller: segundoNomCtrl,
                            decoration: const InputDecoration(
                                labelText: 'Segundo Nombre'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: TextFormField(
                            controller: apePatCtrl,
                            decoration: const InputDecoration(
                                labelText: 'Apellido Paterno *'),
                            validator: (v) => (v == null || v.trim().isEmpty)
                                ? 'Obligatorio'
                                : null,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextFormField(
                            controller: apeMatCtrl,
                            decoration: const InputDecoration(
                                labelText: 'Apellido Materno'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: TextFormField(
                            controller: telCtrl,
                            keyboardType: TextInputType.phone,
                            decoration: const InputDecoration(
                              labelText: 'Teléfono / WhatsApp',
                              prefixIcon: Icon(Icons.phone_android),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: DropdownButtonFormField<int>(
                            value: rolSeleccionado,
                            decoration: const InputDecoration(labelText: 'Rol'),
                            items: _roles
                                .map((r) => DropdownMenuItem<int>(
                                      value: (r['id'] as num).toInt(),
                                      child: Text(r['nombre'].toString()),
                                    ))
                                .toList(),
                            onChanged: esMiCuenta
                                ? null
                                : (v) {
                                    if (v != null) {
                                      setDialogState(() => rolSeleccionado = v);
                                    }
                                  },
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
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
                      if (!formKey.currentState!.validate()) return;
                      setDialogState(() => guardando = true);
                      try {
                        await _servicio.actualizarDatosUsuario(
                          usuarioId: uid,
                          primerNombre: primerNomCtrl.text,
                          segundoNombre: segundoNomCtrl.text,
                          apellidoPaterno: apePatCtrl.text,
                          apellidoMaterno: apeMatCtrl.text,
                          telefono: telCtrl.text,
                          rolId: rolSeleccionado,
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
          content: Text('Datos del usuario actualizados'),
          backgroundColor: Colors.green,
        ),
      );
    }
  }

  // =========================================================================
  // DELETE: CONFIRMAR Y ELIMINAR USUARIO
  // =========================================================================

  Future<void> _confirmarEliminarUsuario(FilaUsuarioDB usr) async {
    final nombre = _armarNombreCompleto(usr);
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Eliminar Usuario'),
        content: Text(
          '¿Seguro que deseas eliminar permanentemente a "$nombre" (${usr['email']})?\n\n'
          'Nota: Si este cliente ya tiene pedidos registrados, primero deberás eliminar sus órdenes o conservar su cuenta.',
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
      await _servicio.eliminarUsuario(usr['id'].toString());
      await _cargarTodo();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Usuario eliminado correctamente'),
          backgroundColor: _azulKlein,
        ),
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

  Future<void> _cambiarRol(FilaUsuarioDB usuario, int nuevoRolId) async {
    final nombre = _armarNombreCompleto(usuario);
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Confirmar cambio de rol'),
        content: Text(
          '¿Deseas cambiar el rol de "$nombre" a ${nuevoRolId == 1 ? 'Administrador' : 'Cliente'}?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Confirmar'),
          ),
        ],
      ),
    );

    if (confirmar != true) return;

    try {
      await _servicio.cambiarRolUsuario(
        usuarioId: usuario['id'].toString(),
        nuevoRolId: nuevoRolId,
      );
      await _cargarTodo();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Rol actualizado correctamente'),
          backgroundColor: Colors.green,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('$e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  Widget _construirContenido() {
    final miId = ConfiguracionSupabase.cliente.auth.currentUser?.id;

    final usuariosFiltrados = _usuarios.where((u) {
      final int rolId = (u['rol_id'] as num?)?.toInt() ?? 2;
      if (_filtroRolId != null && rolId != _filtroRolId) return false;

      if (_filtroBusqueda.isEmpty) return true;
      final nombre = _armarNombreCompleto(u).toLowerCase();
      final email = (u['email'] ?? '').toString().toLowerCase();
      final tel = (u['telefono'] ?? '').toString().toLowerCase();
      return nombre.contains(_filtroBusqueda) ||
          email.contains(_filtroBusqueda) ||
          tel.contains(_filtroBusqueda);
    }).toList();

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 880),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _buscadorCtrl,
                      onChanged: (v) =>
                          setState(() => _filtroBusqueda = v.toLowerCase()),
                      decoration: InputDecoration(
                        hintText: 'Buscar por nombre, correo o teléfono...',
                        prefixIcon:
                            const Icon(Icons.person_search, color: _azulKlein),
                        suffixIcon: _filtroBusqueda.isNotEmpty
                            ? IconButton(
                                icon: const Icon(Icons.clear),
                                onPressed: () {
                                  _buscadorCtrl.clear();
                                  setState(() => _filtroBusqueda = '');
                                },
                              )
                            : null,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: _naranjaPapaya,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 14),
                    ),
                    onPressed: _abrirDialogoCrearUsuario,
                    icon: const Icon(Icons.person_add),
                    label: const Text('Nuevo'),
                  ),
                ],
              ),
            ),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: Row(
                children: [
                  ChoiceChip(
                    label: Text('Todos (${_usuarios.length})'),
                    selected: _filtroRolId == null,
                    onSelected: (_) => setState(() => _filtroRolId = null),
                  ),
                  const SizedBox(width: 8),
                  ChoiceChip(
                    label: const Text('Clientes'),
                    selected: _filtroRolId == 2,
                    onSelected: (_) => setState(() => _filtroRolId = 2),
                  ),
                  const SizedBox(width: 8),
                  ChoiceChip(
                    label: const Text('Administradores'),
                    selected: _filtroRolId == 1,
                    onSelected: (_) => setState(() => _filtroRolId = 1),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            Expanded(
              child: _cargando
                  ? const Center(child: CircularProgressIndicator())
                  : usuariosFiltrados.isEmpty
                      ? const Center(
                          child: Text('No se encontraron usuarios.'),
                        )
                      : RefreshIndicator(
                          onRefresh: _cargarTodo,
                          child: ListView.separated(
                            padding: const EdgeInsets.fromLTRB(16, 8, 16, 84),
                            itemCount: usuariosFiltrados.length,
                            separatorBuilder: (_, __) =>
                                const SizedBox(height: 10),
                            itemBuilder: (context, idx) {
                              final usr = usuariosFiltrados[idx];
                              final String uid = usr['id'].toString();
                              final bool esMiCuenta = uid == miId;
                              final int rolActual =
                                  (usr['rol_id'] as num?)?.toInt() ?? 2;
                              final bool esAdmin = rolActual == 1;

                              return Card(
                                child: Padding(
                                  padding: const EdgeInsets.all(14),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          CircleAvatar(
                                            backgroundColor: esAdmin
                                                ? _azulKlein.withValues(
                                                    alpha: 0.12)
                                                : Colors.teal.shade100,
                                            child: Icon(
                                              esAdmin
                                                  ? Icons.admin_panel_settings
                                                  : Icons.person,
                                              color: esAdmin
                                                  ? _azulKlein
                                                  : Colors.teal.shade800,
                                            ),
                                          ),
                                          const SizedBox(width: 12),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Row(
                                                  children: [
                                                    Expanded(
                                                      child: Text(
                                                        _armarNombreCompleto(
                                                            usr),
                                                        style: const TextStyle(
                                                          fontWeight:
                                                              FontWeight.bold,
                                                          fontSize: 15,
                                                        ),
                                                      ),
                                                    ),
                                                    if (esMiCuenta)
                                                      Container(
                                                        padding:
                                                            const EdgeInsets
                                                                .symmetric(
                                                                horizontal: 8,
                                                                vertical: 2),
                                                        decoration:
                                                            BoxDecoration(
                                                          color: Colors
                                                              .amber.shade100,
                                                          borderRadius:
                                                              BorderRadius
                                                                  .circular(10),
                                                        ),
                                                        child: const Text(
                                                          'Tú',
                                                          style: TextStyle(
                                                              fontSize: 11,
                                                              fontWeight:
                                                                  FontWeight
                                                                      .bold),
                                                        ),
                                                      ),
                                                  ],
                                                ),
                                                const SizedBox(height: 2),
                                                Text(
                                                  'Correo: ${usr['email'] ?? 'N/A'}\nTeléfono: ${usr['telefono'] ?? 'No registrado'}',
                                                  style: TextStyle(
                                                    fontSize: 13,
                                                    color: Colors.grey.shade700,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
                                      const Divider(height: 18),
                                      Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.spaceBetween,
                                        children: [
                                          if (_roles.isNotEmpty)
                                            DropdownButton<int>(
                                              value: rolActual,
                                              isDense: true,
                                              items: _roles
                                                  .map((r) =>
                                                      DropdownMenuItem<int>(
                                                        value: (r['id'] as num)
                                                            .toInt(),
                                                        child: Text(r['nombre']
                                                            .toString()),
                                                      ))
                                                  .toList(),
                                              onChanged: esMiCuenta
                                                  ? null
                                                  : (nuevoRol) {
                                                      if (nuevoRol != null &&
                                                          nuevoRol !=
                                                              rolActual) {
                                                        _cambiarRol(
                                                            usr, nuevoRol);
                                                      }
                                                    },
                                            ),
                                          Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              OutlinedButton.icon(
                                                onPressed: () =>
                                                    _abrirDialogoEditarUsuario(
                                                        usr),
                                                icon: const Icon(
                                                    Icons.edit_outlined,
                                                    size: 17,
                                                    color: _azulKlein),
                                                label: const Text('Editar'),
                                              ),
                                              if (!esMiCuenta) ...[
                                                const SizedBox(width: 8),
                                                IconButton(
                                                  icon: const Icon(
                                                      Icons.delete_outline,
                                                      color: Colors.red),
                                                  tooltip: 'Eliminar usuario',
                                                  onPressed: () =>
                                                      _confirmarEliminarUsuario(
                                                          usr),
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
        title: const Text('Gestión de Usuarios y Clientes'),
        backgroundColor: _azulKlein,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Actualizar lista',
            onPressed: _cargarTodo,
          ),
        ],
      ),
      body: _construirContenido(),
    );
  }
}