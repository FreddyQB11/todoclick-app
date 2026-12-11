class ItemCarrito {
  final int productoId;
  final int varianteId;
  final String nombreProducto;
  final String descripcionVariante;
  final String urlPortada;
  final double precioUnitario;
  final int stockDisponible;
  int cantidad;

  ItemCarrito({
    required this.productoId,
    required this.varianteId,
    required this.nombreProducto,
    required this.descripcionVariante,
    required this.urlPortada,
    required this.precioUnitario,
    required this.stockDisponible,
    this.cantidad = 1,
  });

  double get subtotal => precioUnitario * cantidad;

  Map<String, dynamic> toJsonRpc() {
    return {
      'variante_id': varianteId,
      'cantidad': cantidad,
    };
  }
}