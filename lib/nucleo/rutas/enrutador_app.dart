import 'package:go_router/go_router.dart';
import '../../modulos/administrador/pantallas/pantalla_panel_admin.dart';
import '../../modulos/autenticacion/pantallas/pantalla_login.dart';
import '../../modulos/autenticacion/pantallas/pantalla_registro.dart';
import '../../modulos/carrito/pantallas/pantalla_carrito.dart';
import '../../modulos/catalogo/pantallas/pantalla_catalogo.dart';
import '../../modulos/pedidos/pantallas/pantalla_mis_pedidos.dart';
import '../../modulos/perfil/pantallas/pantalla_favoritos.dart';
import '../../modulos/perfil/pantallas/pantalla_mi_perfil.dart';
import '../configuracion/configuracion_supabase.dart';
import '../widgets/marco_principal_tienda.dart';

final GoRouter enrutadorApp = GoRouter(
  initialLocation: '/login',
  redirect: (context, state) async {
    final supabase = ConfiguracionSupabase.cliente;
    final sesion = supabase.auth.currentSession;
    final enRutaAuth = state.matchedLocation == '/login' ||
        state.matchedLocation == '/registro';

    if (sesion == null && !enRutaAuth) return '/login';

    if (sesion != null && state.matchedLocation.startsWith('/admin')) {
      final perfil = await supabase
          .from('perfiles')
          .select('rol_id')
          .eq('id', sesion.user.id)
          .maybeSingle();

      final int rolId = (perfil?['rol_id'] as num?)?.toInt() ?? 2;
      if (rolId != 1) {
        return '/catalogo';
      }
    }

    return null;
  },
  routes: [
    GoRoute(
      path: '/login',
      builder: (context, state) => const PantallaLogin(),
    ),
    GoRoute(
      path: '/registro',
      builder: (context, state) => const PantallaRegistro(),
    ),
    ShellRoute(
      builder: (context, state, child) => MarcoPrincipalTienda(
        rutaActual: state.matchedLocation,
        child: child,
      ),
      routes: [
        GoRoute(
          path: '/catalogo',
          builder: (context, state) => const PantallaCatalogo(),
        ),
        GoRoute(
          path: '/favoritos',
          builder: (context, state) => const PantallaFavoritos(),
        ),
        GoRoute(
          path: '/mis-pedidos',
          builder: (context, state) => const PantallaMisPedidos(),
        ),
        GoRoute(
          path: '/mi-perfil',
          builder: (context, state) => const PantallaMiPerfil(),
        ),
      ],
    ),
    GoRoute(
      path: '/carrito',
      builder: (context, state) => const PantallaCarrito(),
    ),
    GoRoute(
      path: '/admin',
      builder: (context, state) => const PantallaPanelAdmin(),
    ),
  ],
);