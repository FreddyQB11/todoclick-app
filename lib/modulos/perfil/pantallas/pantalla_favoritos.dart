import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../administrador/servicios/servicio_admin_productos.dart';
import '../servicios/servicio_perfil_favoritos.dart';

class PantallaFavoritos extends StatefulWidget {
  const PantallaFavoritos({super.key});

  @override
  State<PantallaFavoritos> createState() => _PantallaFavoritosState();
}

class _PantallaFavoritosState extends State<PantallaFavoritos> {
  final _servicioFav = ServicioPerfilFavoritos();
  final _servicioProd = ServicioAdminProductos();

  bool _cargando = true;
  List<FilaDB> _productosFavoritos = [];

  @override
  void initState() {
    super.initState();
    _cargarFavoritos();
  }

  Future<void> _cargarFavoritos() async {
    setState(() => _cargando = true);
    try {
      final idsFav = await _servicioFav.obtenerIdsFavoritos();
      final todosProds = await _servicioProd.listarProductosConDetalle();
      if (!mounted) return;

      final filtrados = todosProds.where((p) {
        final id = (p['id'] as num).toInt();
        return p['activo'] == true && idsFav.contains(id);
      }).toList();

      setState(() {
        _productosFavoritos = filtrados;
        _cargando = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _cargando = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error al cargar favoritos: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  Future<void> _quitarDeFavoritos(int productoId) async {
    await _servicioFav.alternarFavorito(productoId);
    await _cargarFavoritos();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Eliminado de tu lista de favoritos.')),
    );
  }

  @override
  Widget build(BuildContext context) {
    const Color naranjaPapaya = Color(0xFFFF7711);

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1100),
        child: _cargando
            ? const Center(child: CircularProgressIndicator())
            : _productosFavoritos.isEmpty
                ? Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.favorite_border,
                            size: 72, color: Colors.grey),
                        const SizedBox(height: 12),
                        const Text(
                          'Tu lista de deseos está vacía.',
                          style: TextStyle(fontSize: 16),
                        ),
                        const SizedBox(height: 16),
                        FilledButton(
                          onPressed: () => context.go('/catalogo'),
                          child: const Text('Explorar catálogo'),
                        ),
                      ],
                    ),
                  )
                : GridView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 84),
                    gridDelegate:
                        const SliverGridDelegateWithMaxCrossAxisExtent(
                      maxCrossAxisExtent: 260,
                      childAspectRatio: 0.68,
                      crossAxisSpacing: 14,
                      mainAxisSpacing: 14,
                    ),
                    itemCount: _productosFavoritos.length,
                    itemBuilder: (context, idx) {
                      final prod = _productosFavoritos[idx];
                      final int prodId = (prod['id'] as num).toInt();
                      final imgs =
                          List<FilaDB>.from(prod['imagenes_producto'] ?? []);
                      imgs.sort((a, b) =>
                          (a['orden'] ?? 99).compareTo(b['orden'] ?? 99));
                      final portada = imgs.isNotEmpty
                          ? imgs.first['url_imagen'].toString()
                          : '';

                      return Card(
                        clipBehavior: Clip.antiAlias,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(
                              child: Stack(
                                fit: StackFit.expand,
                                children: [
                                  portada.isNotEmpty
                                      ? Image.network(portada,
                                          fit: BoxFit.cover)
                                      : Container(
                                          color: Colors.grey.shade100,
                                          child: const Icon(Icons.image),
                                        ),
                                  Positioned(
                                    top: 8,
                                    right: 8,
                                    child: CircleAvatar(
                                      backgroundColor: Colors.white,
                                      radius: 18,
                                      child: IconButton(
                                        padding: EdgeInsets.zero,
                                        icon: const Icon(Icons.favorite,
                                            color: Colors.red, size: 20),
                                        tooltip: 'Quitar de favoritos',
                                        onPressed: () =>
                                            _quitarDeFavoritos(prodId),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.all(12),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    prod['nombre'].toString(),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: GoogleFonts.poppins(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 14.5),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    'Bs. ${prod['precio_base']}',
                                    style: GoogleFonts.poppins(
                                      color: naranjaPapaya,
                                      fontWeight: FontWeight.w900,
                                      fontSize: 15.5,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  SizedBox(
                                    width: double.infinity,
                                    child: OutlinedButton(
                                      onPressed: () => context.go('/catalogo'),
                                      child: const Text('Ver en tienda'),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
      ),
    );
  }
}