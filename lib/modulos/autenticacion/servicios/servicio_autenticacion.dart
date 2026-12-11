import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../nucleo/configuracion/configuracion_supabase.dart';

typedef PerfilMap = Map<String, dynamic>;

class ServicioAutenticacion {
  final SupabaseClient _supabase = ConfiguracionSupabase.cliente;

  User? get usuarioActual => _supabase.auth.currentUser;

  /// Registra un nuevo usuario y dispara el trigger hacia public.perfiles
  Future<AuthResponse> registrarUsuario({
    required String correo,
    required String contrasena,
    required String primerNombre,
    String? segundoNombre,
    required String apellidoPaterno,
    String? apellidoMaterno,
    String? telefono,
  }) async {
    return await _supabase.auth.signUp(
      email: correo.trim(),
      password: contrasena,
      data: {
        'primer_nombre': primerNombre.trim(),
        'segundo_nombre': segundoNombre?.trim() ?? '',
        'apellido_paterno': apellidoPaterno.trim(),
        'apellido_materno': apellidoMaterno?.trim() ?? '',
        'telefono': telefono?.trim() ?? '',
      },
    );
  }

  /// Inicia sesión con correo y contraseña
  Future<AuthResponse> iniciarSesion({
    required String correo,
    required String contrasena,
  }) async {
    return await _supabase.auth.signInWithPassword(
      email: correo.trim(),
      password: contrasena,
    );
  }

  /// Obtiene el perfil y rol_id del usuario autenticado (1 = admin, 2 = cliente)
  Future<PerfilMap?> obtenerPerfilActual() async {
    final usuario = usuarioActual;
    if (usuario == null) return null;

    final datos = await _supabase
        .from('perfiles')
        .select('id, rol_id, primer_nombre, apellido_paterno')
        .eq('id', usuario.id)
        .maybeSingle();

    return datos;
  }

  Future<void> cerrarSesion() async {
    await _supabase.auth.signOut();
  }
}