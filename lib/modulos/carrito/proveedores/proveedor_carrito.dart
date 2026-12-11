import 'package:flutter/material.dart';
import '../modelos/item_carrito.dart';

class ProveedorCarrito extends ChangeNotifier {
  final List<ItemCarrito> _items = [];

  List<ItemCarrito> get items => List.unmodifiable(_items);

  int get totalArticulos =>
      _items.fold(0, (suma, item) => suma + item.cantidad);

  double get totalPagar =>
      _items.fold(0.0, (suma, item) => suma + item.subtotal);

  bool agregarProducto(ItemCarrito nuevo) {
    final indice =
        _items.indexWhere((item) => item.varianteId == nuevo.varianteId);

    if (indice != -1) {
      if (_items[indice].cantidad + nuevo.cantidad >
          _items[indice].stockDisponible) {
        return false; // Supera el stock disponible
      }
      _items[indice].cantidad += nuevo.cantidad;
    } else {
      if (nuevo.cantidad > nuevo.stockDisponible) return false;
      _items.add(nuevo);
    }
    notifyListeners();
    return true;
  }

  void cambiarCantidad(int varianteId, int delta) {
    final indice = _items.indexWhere((i) => i.varianteId == varianteId);
    if (indice == -1) return;

    final nuevaCantidad = _items[indice].cantidad + delta;
    if (nuevaCantidad <= 0) {
      _items.removeAt(indice);
    } else if (nuevaCantidad <= _items[indice].stockDisponible) {
      _items[indice].cantidad = nuevaCantidad;
    }
    notifyListeners();
  }

  void eliminarItem(int varianteId) {
    _items.removeWhere((i) => i.varianteId == varianteId);
    notifyListeners();
  }

  void vaciarCarrito() {
    _items.clear();
    notifyListeners();
  }
}