import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../nucleo/configuracion/configuracion_supabase.dart';

typedef FilaUsuarioDB = Map<String, dynamic>;

class ServicioAdminUsuarios {
  final SupabaseClient _supabase = ConfiguracionSupabase.cliente;

  /// Lista todos los usuarios registrados (con email desde auth.users y rol)
  Future<List<FilaUsuarioDB>> listarUsuarios() async {
    final datos = await _supabase.rpc('obtener_usuarios_admin');
    return List<FilaUsuarioDB>.from(datos as List);
  }

  /// Obtiene los roles disponibles (1 = Administrador, 2 = Cliente)
  Future<List<FilaUsuarioDB>> obtenerRoles() async {
    final datos = await _supabase
        .from('roles')
        .select('id, nombre, descripcion')
        .order('id');
    return List<FilaUsuarioDB>.from(datos);
  }

  /// CREATE: Crea un nuevo usuario/cliente sin cerrar la sesión actual del Admin
  Future<void> crearUsuarioAdmin({
    required String email,
    required String password,
    required String primerNombre,
    String segundoNombre = '',
    required String apellidoPaterno,
    String apellidoMaterno = '',
    String telefono = '',
    int rolId = 2,
  }) async {
    final String urlBase = _supabase.rest.url.replaceFirst('/rest/v1', '');
    final String anonKey = _supabase.headers['apikey'] ?? '';

    final clienteTemporal = SupabaseClient(
      urlBase,
      anonKey,
      authOptions: const AuthClientOptions(
        authFlowType: AuthFlowType.implicit,
      ),
    );

    try {
      final respuesta = await clienteTemporal.auth.signUp(
        email: email.trim(),
        password: password,
        data: {
          'primer_nombre': primerNombre.trim(),
          'segundo_nombre': segundoNombre.trim(),
          'apellido_paterno': apellidoPaterno.trim(),
          'apellido_materno': apellidoMaterno.trim(),
          'telefono': telefono.trim(),
        },
      );

      final nuevoUsuario = respuesta.user;
      if (nuevoUsuario == null) {
        throw Exception('No se pudo registrar el usuario en autenticación.');
      }

      // Esperar brevemente a que el trigger cree la fila en perfiles y actualizar sus datos completos
      await Future.delayed(const Duration(milliseconds: 500));

      await _supabase.from('perfiles').upsert({
        'id': nuevoUsuario.id,
        'primer_nombre': primerNombre.trim(),
        'segundo_nombre': segundoNombre.trim(),
        'apellido_paterno': apellidoPaterno.trim(),
        'apellido_materno': apellidoMaterno.trim(),
        'telefono': telefono.trim(),
        'rol_id': rolId,
      });
    } finally {
      await clienteTemporal.dispose();
    }
  }

  /// UPDATE: Actualiza datos personales y rol de un usuario en public.perfiles
  Future<void> actualizarDatosUsuario({
    required String usuarioId,
    required String primerNombre,
    String segundoNombre = '',
    required String apellidoPaterno,
    String apellidoMaterno = '',
    String telefono = '',
    required int rolId,
  }) async {
    final actual = _supabase.auth.currentUser;
    if (actual != null && actual.id == usuarioId && rolId != 1) {
      throw Exception(
          'Por seguridad no puedes quitarte el rol de Administrador a ti mismo.');
    }

    await _supabase.from('perfiles').update({
      'primer_nombre': primerNombre.trim(),
      'segundo_nombre': segundoNombre.trim(),
      'apellido_paterno': apellidoPaterno.trim(),
      'apellido_materno': apellidoMaterno.trim(),
      'telefono': telefono.trim(),
      'rol_id': rolId,
    }).eq('id', usuarioId);
  }

  /// Cambia únicamente el rol de un usuario en public.perfiles
  Future<void> cambiarRolUsuario({
    required String usuarioId,
    required int nuevoRolId,
  }) async {
    final actual = _supabase.auth.currentUser;
    if (actual != null && actual.id == usuarioId && nuevoRolId != 1) {
      throw Exception(
          'Por seguridad no puedes quitarte el rol de Administrador a ti mismo.');
    }

    await _supabase
        .from('perfiles')
        .update({'rol_id': nuevoRolId})
        .eq('id', usuarioId);
  }

  /// DELETE: Elimina un usuario mediante la función RPC segura
  Future<void> eliminarUsuario(String usuarioId) async {
    final actual = _supabase.auth.currentUser;
    if (actual != null && actual.id == usuarioId) {
      throw Exception('No puedes eliminar tu propia cuenta.');
    }

    await _supabase.rpc(
      'eliminar_usuario_admin',
      params: {'usuario_id_objetivo': usuarioId},
    );
  }
}