import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import '../../modulos/autenticacion/servicios/servicio_autenticacion.dart';
import '../../modulos/carrito/proveedores/proveedor_carrito.dart';
import '../configuracion/configuracion_supabase.dart';

class MarcoPrincipalTienda extends StatefulWidget {
  final Widget child;
  final String rutaActual;

  const MarcoPrincipalTienda({
    super.key,
    required this.child,
    required this.rutaActual,
  });

  @override
  State<MarcoPrincipalTienda> createState() => _MarcoPrincipalTiendaState();
}

class _MarcoPrincipalTiendaState extends State<MarcoPrincipalTienda> {
  static const Color _azulKlein = Color(0xFF0033AA);
  static const Color _naranjaPapaya = Color(0xFFFF7711);

  bool _esAdmin = false;
  String _nombreUsuario = '';

  @override
  void initState() {
    super.initState();
    _cargarDatosUsuario();
  }

  Future<void> _cargarDatosUsuario() async {
    final usuario = ConfiguracionSupabase.cliente.auth.currentUser;
    if (usuario == null) return;
    final perfil = await ConfiguracionSupabase.cliente
        .from('perfiles')
        .select('rol_id, primer_nombre, apellido_paterno')
        .eq('id', usuario.id)
        .maybeSingle();
    if (!mounted) return;
    final pNombre = (perfil?['primer_nombre'] ?? '').toString().trim();
    final aPaterno = (perfil?['apellido_paterno'] ?? '').toString().trim();
    setState(() {
      _esAdmin = ((perfil?['rol_id'] as num?)?.toInt() ?? 2) == 1;
      _nombreUsuario = '$pNombre $aPaterno'.trim();
    });
  }

  int _indiceActual() {
    if (widget.rutaActual.startsWith('/favoritos')) return 1;
    if (widget.rutaActual.startsWith('/mis-pedidos')) return 2;
    if (widget.rutaActual.startsWith('/mi-perfil')) return 3;
    return 0;
  }

  Map<String, String> _datosEncabezado() {
    switch (_indiceActual()) {
      case 1:
        return {
          'titulo': 'Mis Favoritos',
          'descripcion': 'Productos guardados en tu lista de deseos',
        };
      case 2:
        return {
          'titulo': 'Mis Pedidos',
          'descripcion': 'Seguimiento de compras, notas PDF y soporte WhatsApp',
        };
      case 3:
        return {
          'titulo': 'Mi Perfil y Direcciones',
          'descripcion': 'Administra tus datos personales y puntos de entrega',
        };
      default:
        return {
          'titulo': 'Catálogo TodoClick',
          'descripcion': 'Tu tienda multirrubro en un solo lugar',
        };
    }
  }

  void _cambiarPestana(int indice) {
    switch (indice) {
      case 0:
        context.go('/catalogo');
        break;
      case 1:
        context.go('/favoritos');
        break;
      case 2:
        context.go('/mis-pedidos');
        break;
      case 3:
        context.go('/mi-perfil');
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final carrito = context.watch<ProveedorCarrito>();
    final encabezado = _datosEncabezado();

    return Scaffold(
      // 1. APP BAR: LOGO + NOMBRE CLIENTE/ADMIN + MENÚ/ACCIONES
      appBar: AppBar(
        backgroundColor: Colors.white,
        foregroundColor: _azulKlein,
        elevation: 0,
        scrolledUnderElevation: 0,
        titleSpacing: 12,
        title: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: InkWell(
            onTap: () => context.go('/catalogo'),
            borderRadius: BorderRadius.circular(8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: _azulKlein.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.touch_app_rounded,
                    color: _naranjaPapaya,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 8),
                RichText(
                  text: TextSpan(
                    children: [
                      TextSpan(
                        text: 'Todo',
                        style: GoogleFonts.poppins(
                          fontSize: 22,
                          fontWeight: FontWeight.w900,
                          color: _azulKlein,
                          letterSpacing: -0.8,
                        ),
                      ),
                      TextSpan(
                        text: 'Click',
                        style: GoogleFonts.playball(
                          fontSize: 26,
                          fontWeight: FontWeight.bold,
                          color: _naranjaPapaya,
                        ),
                      ),
                    ],
                  ),
                ),
                if (_nombreUsuario.isNotEmpty) ...[
                  const SizedBox(width: 8),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: _esAdmin
                          ? _azulKlein
                          : _azulKlein.withValues(alpha: 0.10),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      _esAdmin
                          ? 'Admin: $_nombreUsuario'
                          : 'Cliente: $_nombreUsuario',
                      style: TextStyle(
                        color: _esAdmin ? Colors.white : _azulKlein,
                        fontSize: 10.5,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 0.2,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        actions: [
          Stack(
            alignment: Alignment.center,
            children: [
              IconButton(
                icon:
                    const Icon(Icons.shopping_cart_outlined, color: _azulKlein),
                tooltip: 'Mi carrito',
                onPressed: () => context.go('/carrito'),
              ),
              if (carrito.totalArticulos > 0)
                Positioned(
                  top: 6,
                  right: 6,
                  child: Container(
                    padding: const EdgeInsets.all(4),
                    decoration: const BoxDecoration(
                      color: _naranjaPapaya,
                      shape: BoxShape.circle,
                    ),
                    child: Text(
                      '${carrito.totalArticulos}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          PopupMenuButton<String>(
            icon: const Icon(Icons.menu, color: _azulKlein),
            tooltip: 'Menú',
            onSelected: (opcion) async {
              if (opcion == 'admin') {
                context.go('/admin');
              } else if (opcion == 'carrito') {
                context.go('/carrito');
              } else if (opcion == 'salir') {
                await ServicioAutenticacion().cerrarSesion();
                if (context.mounted) context.go('/login');
              }
            },
            itemBuilder: (ctx) => [
              if (_esAdmin)
                const PopupMenuItem(
                  value: 'admin',
                  child: Row(
                    children: [
                      Icon(Icons.admin_panel_settings, color: _azulKlein),
                      SizedBox(width: 10),
                      Text('Panel Administrador',
                          style: TextStyle(fontWeight: FontWeight.bold)),
                    ],
                  ),
                ),
              const PopupMenuItem(
                value: 'carrito',
                child: Row(
                  children: [
                    Icon(Icons.shopping_bag_outlined, color: _azulKlein),
                    SizedBox(width: 10),
                    Text('Ir al Carrito y Pago'),
                  ],
                ),
              ),
              const PopupMenuDivider(),
              const PopupMenuItem(
                value: 'salir',
                child: Row(
                  children: [
                    Icon(Icons.logout, color: Colors.red),
                    SizedBox(width: 10),
                    Text('Cerrar Sesión', style: TextStyle(color: Colors.red)),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),

      // 2. HEADER DE PANTALLA + 3. BODY
      body: Column(
        children: [
          Container(
            width: double.infinity,
            decoration: const BoxDecoration(
              color: _azulKlein,
              borderRadius: BorderRadius.vertical(bottom: Radius.circular(20)),
            ),
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1068),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      encabezado['titulo']!,
                      style: GoogleFonts.poppins(
                        color: Colors.white,
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      encabezado['descripcion']!,
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Expanded(child: widget.child),
        ],
      ),

      // 4. FAB CONTEXTUAL DE CARRITO
      floatingActionButton: carrito.totalArticulos > 0
          ? FloatingActionButton.extended(
              backgroundColor: _naranjaPapaya,
              foregroundColor: Colors.white,
              onPressed: () => context.go('/carrito'),
              icon: const Icon(Icons.shopping_cart_checkout),
              label: Text(
                'Carrito (${carrito.totalArticulos}) • Bs. ${carrito.totalPagar.toStringAsFixed(2)}',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            )
          : null,

      // 5. BOTTOM NAVBAR PERSISTENTE
      bottomNavigationBar: NavigationBar(
        selectedIndex: _indiceActual(),
        onDestinationSelected: _cambiarPestana,
        backgroundColor: Colors.white,
        indicatorColor: _azulKlein.withValues(alpha: 0.14),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.storefront_outlined),
            selectedIcon: Icon(Icons.storefront, color: _azulKlein),
            label: 'Inicio',
          ),
          NavigationDestination(
            icon: Icon(Icons.favorite_border),
            selectedIcon: Icon(Icons.favorite, color: _naranjaPapaya),
            label: 'Favoritos',
          ),
          NavigationDestination(
            icon: Icon(Icons.receipt_long_outlined),
            selectedIcon: Icon(Icons.receipt_long, color: _azulKlein),
            label: 'Pedidos',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outline),
            selectedIcon: Icon(Icons.person, color: _azulKlein),
            label: 'Perfil',
          ),
        ],
      ),
    );
  }
}