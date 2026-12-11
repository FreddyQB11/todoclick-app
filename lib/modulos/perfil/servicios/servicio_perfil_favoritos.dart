import '../../../nucleo/configuracion/configuracion_supabase.dart';

typedef FilaPerfilDB = Map<String, dynamic>;

class ServicioPerfilFavoritos {
  final _cliente = ConfiguracionSupabase.cliente;

  String get _uid {
    final user = _cliente.auth.currentUser;
    if (user == null) throw Exception('Sesión no iniciada');
    return user.id;
  }

  // ==================== PERFIL ====================

  Future<FilaPerfilDB?> obtenerMiPerfil() async {
    final res = await _cliente
        .from('perfiles')
        .select('*')
        .eq('id', _uid)
        .maybeSingle();
    return res != null ? FilaPerfilDB.from(res) : null;
  }

  Future<void> actualizarMiPerfil({
    required String primerNombre,
    String? segundoNombre,
    required String apellidoPaterno,
    String? apellidoMaterno,
    String? telefono,
  }) async {
    await _cliente.from('perfiles').update({
      'primer_nombre': primerNombre.trim(),
      'segundo_nombre': (segundoNombre != null && segundoNombre.trim().isNotEmpty)
          ? segundoNombre.trim()
          : null,
      'apellido_paterno': apellidoPaterno.trim(),
      'apellido_materno':
          (apellidoMaterno != null && apellidoMaterno.trim().isNotEmpty)
              ? apellidoMaterno.trim()
              : null,
      'telefono': (telefono != null && telefono.trim().isNotEmpty)
          ? telefono.trim()
          : null,
    }).eq('id', _uid);
  }

  // ==================== DIRECCIONES ====================

  Future<List<FilaPerfilDB>> listarMisDirecciones() async {
    final res = await _cliente
        .from('direcciones')
        .select('*')
        .eq('perfil_id', _uid)
        .eq('activa', true)
        .order('es_principal', ascending: false)
        .order('id', ascending: false);

    return (res as List).map((e) => FilaPerfilDB.from(e as Map)).toList();
  }

  Future<void> agregarDireccion({
    required String ciudad,
    required String zonaBarrio,
    required String calleNumero,
    String? referencia,
    bool esPrincipal = false,
  }) async {
    if (esPrincipal) {
      await _cliente
          .from('direcciones')
          .update({'es_principal': false}).eq('perfil_id', _uid);
    }

    await _cliente.from('direcciones').insert({
      'perfil_id': _uid,
      'ciudad': ciudad.trim(),
      'zona_barrio': zonaBarrio.trim(),
      'calle_numero': calleNumero.trim(),
      'referencia': (referencia != null && referencia.trim().isNotEmpty)
          ? referencia.trim()
          : null,
      'es_principal': esPrincipal,
      'activa': true,
    });
  }

  Future<void> marcarDireccionPrincipal(int direccionId) async {
    await _cliente
        .from('direcciones')
        .update({'es_principal': false}).eq('perfil_id', _uid);
    await _cliente
        .from('direcciones')
        .update({'es_principal': true}).eq('id', direccionId);
  }

  /// Borrado lógico: oculta la dirección (activa = false) sin eliminar pedidos asociados.
  /// Si era la dirección principal, promueve automáticamente otra dirección activa.
  Future<void> eliminarDireccion(int direccionId) async {
    final dirActual = await _cliente
        .from('direcciones')
        .select('es_principal')
        .eq('id', direccionId)
        .eq('perfil_id', _uid)
        .maybeSingle();

    final bool eraPrincipal = dirActual?['es_principal'] == true;

    await _cliente
        .from('direcciones')
        .update({
          'activa': false,
          'es_principal': false,
        })
        .eq('id', direccionId)
        .eq('perfil_id', _uid);

    if (eraPrincipal) {
      final restantes = await _cliente
          .from('direcciones')
          .select('id')
          .eq('perfil_id', _uid)
          .eq('activa', true)
          .order('id', ascending: false)
          .limit(1);

      if ((restantes as List).isNotEmpty) {
        final int siguienteId = (restantes.first['id'] as num).toInt();
        await _cliente
            .from('direcciones')
            .update({'es_principal': true}).eq('id', siguienteId);
      }
    }
  }

  // ==================== FAVORITOS (WISHLIST) ====================

  /// Devuelve el conjunto de IDs de productos marcados como favoritos por el usuario
  Future<Set<int>> obtenerIdsFavoritos() async {
    final res = await _cliente
        .from('favoritos')
        .select('producto_id')
        .eq('perfil_id', _uid);

    final lista = res as List;
    return lista.map((e) => (e['producto_id'] as num).toInt()).toSet();
  }

  /// Alterna el estado favorito de un producto (true = agregado, false = quitado)
  Future<bool> alternarFavorito(int productoId) async {
    final existente = await _cliente
        .from('favoritos')
        .select('id')
        .eq('perfil_id', _uid)
        .eq('producto_id', productoId)
        .maybeSingle();

    if (existente != null) {
      await _cliente.from('favoritos').delete().eq('id', existente['id']);
      return false;
    } else {
      await _cliente.from('favoritos').insert({
        'perfil_id': _uid,
        'producto_id': productoId,
      });
      return true;
    }
  }
}