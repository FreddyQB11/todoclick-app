import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import '../configuracion/configuracion_supabase.dart';

typedef FilaPdf = Map<String, dynamic>;

class GeneradorNotaVentaPdf {
  /// Genera y descarga la Nota de Venta en PDF para su posterior apertura e impresión
  static Future<void> generarYMostrarNotaVenta({
    required FilaPdf pedido,
    String? nombreClienteExplicito,
  }) async {
    final doc = pw.Document();

    final int ordenId = (pedido['id'] as num).toInt();
    final String fechaRaw = (pedido['creado_en'] ?? '').toString();
    final String fechaCorta = fechaRaw.contains('T')
        ? fechaRaw.split('T').first
        : DateTime.now().toIso8601String().split('T').first;

    final String estadoNombre =
        pedido['estados_pedido']?['nombre']?.toString().toUpperCase() ??
            'PENDIENTE';

    // Datos del cliente
    String clienteNombre = nombreClienteExplicito ?? '';
    String clienteTelefono = '';
    final perfil = pedido['perfiles'];
    if (perfil != null) {
      clienteNombre =
          '${perfil['primer_nombre'] ?? ''} ${perfil['apellido_paterno'] ?? ''}'
              .trim();
      clienteTelefono = perfil['telefono']?.toString() ?? '';
    }
    if (clienteNombre.isEmpty) {
      final emailActual =
          ConfiguracionSupabase.cliente.auth.currentUser?.email ?? 'Cliente';
      clienteNombre = emailActual;
    }

    // Dirección de entrega
    final dir = pedido['direcciones'];
    final String direccionTexto = dir != null
        ? '${dir['ciudad']} - Zona ${dir['zona_barrio']}, ${dir['calle_numero']}'
            '${(dir['referencia'] != null && dir['referencia'].toString().isNotEmpty) ? ' (${dir['referencia']})' : ''}'
        : 'Recojo / Dirección no especificada';

    // Método y estado de pago
    final pagosRaw = (pedido['pagos'] as List?) ?? [];
    final FilaPdf? pago =
        pagosRaw.isNotEmpty ? FilaPdf.from(pagosRaw.first as Map) : null;
    final String metodoPago =
        pago?['metodos_pago']?['nombre']?.toString() ?? 'No registrado';
    final String estadoPago =
        pago?['estado_pago']?.toString().toUpperCase() ?? 'EN VERIFICACIÓN';

    // Detalle de productos
    final detallesRaw = (pedido['detalle_pedidos'] as List?) ?? [];
    final List<FilaPdf> detalles =
        detallesRaw.map((item) => FilaPdf.from(item as Map)).toList();
    final double totalGeneral = (pedido['total'] as num?)?.toDouble() ?? 0.0;

    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(32),
        build: (pw.Context context) {
          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              // ENCABEZADO CORPORATIVO
              pw.Container(
                padding: const pw.EdgeInsets.all(16),
                decoration: pw.BoxDecoration(
                  color: PdfColors.indigo,
                  borderRadius: pw.BorderRadius.circular(8),
                ),
                child: pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text(
                          'TODOCLICK',
                          style: pw.TextStyle(
                            color: PdfColors.white,
                            fontSize: 22,
                            fontWeight: pw.FontWeight.bold,
                          ),
                        ),
                        pw.SizedBox(height: 4),
                        pw.Text(
                          'Comercio Electrónico Multirrubro - Bolivia',
                          style: const pw.TextStyle(
                            color: PdfColors.white,
                            fontSize: 10,
                          ),
                        ),
                      ],
                    ),
                    pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.end,
                      children: [
                        pw.Text(
                          'NOTA DE VENTA',
                          style: pw.TextStyle(
                            color: PdfColors.white,
                            fontSize: 14,
                            fontWeight: pw.FontWeight.bold,
                          ),
                        ),
                        pw.SizedBox(height: 4),
                        pw.Text(
                          'Orden N° #${ordenId.toString().padLeft(5, '0')}',
                          style: pw.TextStyle(
                            color: PdfColors.amber200,
                            fontSize: 13,
                            fontWeight: pw.FontWeight.bold,
                          ),
                        ),
                        pw.Text(
                          'Fecha: $fechaCorta',
                          style: const pw.TextStyle(
                            color: PdfColors.white,
                            fontSize: 10,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              pw.SizedBox(height: 18),

              // DATOS DEL CLIENTE Y ENTREGA
              pw.Container(
                width: double.infinity,
                padding: const pw.EdgeInsets.all(12),
                decoration: pw.BoxDecoration(
                  border: pw.Border.all(color: PdfColors.grey300),
                  borderRadius: pw.BorderRadius.circular(6),
                ),
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      'DATOS DEL CLIENTE Y ENTREGA',
                      style: pw.TextStyle(
                        fontSize: 11,
                        fontWeight: pw.FontWeight.bold,
                        color: PdfColors.indigo,
                      ),
                    ),
                    pw.Divider(color: PdfColors.grey300, height: 12),
                    pw.Text('Cliente: $clienteNombre',
                        style: const pw.TextStyle(fontSize: 10)),
                    if (clienteTelefono.isNotEmpty)
                      pw.Text('Teléfono: $clienteTelefono',
                          style: const pw.TextStyle(fontSize: 10)),
                    pw.Text('Dirección de envío: $direccionTexto',
                        style: const pw.TextStyle(fontSize: 10)),
                    pw.SizedBox(height: 4),
                    pw.Row(
                      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                      children: [
                        pw.Text('Método de Pago: $metodoPago ($estadoPago)',
                            style: pw.TextStyle(
                                fontSize: 10, fontWeight: pw.FontWeight.bold)),
                        pw.Text('Estado Orden: $estadoNombre',
                            style: pw.TextStyle(
                                fontSize: 10,
                                fontWeight: pw.FontWeight.bold,
                                color: PdfColors.indigo)),
                      ],
                    ),
                  ],
                ),
              ),
              pw.SizedBox(height: 18),

              // TABLA DE ARTÍCULOS
              pw.Text(
                'DETALLE DE PRODUCTOS ADQUIRIDOS',
                style: pw.TextStyle(
                  fontSize: 11,
                  fontWeight: pw.FontWeight.bold,
                  color: PdfColors.indigo,
                ),
              ),
              pw.SizedBox(height: 6),
              pw.TableHelper.fromTextArray(
                headerStyle: pw.TextStyle(
                  color: PdfColors.white,
                  fontWeight: pw.FontWeight.bold,
                  fontSize: 10,
                ),
                headerDecoration:
                    const pw.BoxDecoration(color: PdfColors.indigo),
                cellStyle: const pw.TextStyle(fontSize: 10),
                cellAlignment: pw.Alignment.centerLeft,
                columnWidths: {
                  0: const pw.FlexColumnWidth(1),
                  1: const pw.FlexColumnWidth(4.5),
                  2: const pw.FlexColumnWidth(1.5),
                  3: const pw.FlexColumnWidth(1.5),
                },
                headers: [
                  'Cant.',
                  'Producto / Marca / Variante',
                  'P. Unit.',
                  'Subtotal'
                ],
                data: detalles.map((d) {
                  final varProd = d['variantes_producto'];
                  final prodMap = varProd?['productos'];
                  final nom = prodMap?['nombre']?.toString() ?? 'Artículo';
                  final marca =
                      prodMap?['marcas']?['nombre']?.toString().trim() ?? '';
                  final talla = varProd?['talla']?.toString().trim() ?? '';
                  final color = varProd?['color']?.toString().trim() ?? '';

                  final extras = <String>[];
                  if (marca.isNotEmpty) extras.add('Marca: $marca');
                  if (talla.isNotEmpty) extras.add('Talla: $talla');
                  if (color.isNotEmpty) extras.add('Color: $color');

                  final descVar = extras.isEmpty
                      ? nom
                      : '$nom (${extras.join(' | ')})';

                  final int cant = (d['cantidad'] as num).toInt();
                  final double pUnit =
                      (d['precio_unitario'] as num).toDouble();
                  final double sub = cant * pUnit;

                  return [
                    '$cant',
                    descVar,
                    'Bs. ${pUnit.toStringAsFixed(2)}',
                    'Bs. ${sub.toStringAsFixed(2)}',
                  ];
                }).toList(),
              ),
              pw.SizedBox(height: 16),

              // TOTAL GENERAL
              pw.Align(
                alignment: pw.Alignment.centerRight,
                child: pw.Container(
                  width: 220,
                  padding: const pw.EdgeInsets.all(12),
                  decoration: pw.BoxDecoration(
                    color: PdfColors.grey100,
                    border: pw.Border.all(color: PdfColors.indigo),
                    borderRadius: pw.BorderRadius.circular(6),
                  ),
                  child: pw.Row(
                    mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                    children: [
                      pw.Text(
                        'TOTAL A PAGAR:',
                        style: pw.TextStyle(
                          fontWeight: pw.FontWeight.bold,
                          fontSize: 11,
                        ),
                      ),
                      pw.Text(
                        'Bs. ${totalGeneral.toStringAsFixed(2)}',
                        style: pw.TextStyle(
                          fontWeight: pw.FontWeight.bold,
                          fontSize: 13,
                          color: PdfColors.indigo,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              pw.Spacer(),

              // PIE DE PÁGINA
              pw.Divider(color: PdfColors.grey400),
              pw.Center(
                child: pw.Text(
                  'Gracias por comprar en TodoClick. Este documento constituye un comprobante digital de pedido.',
                  style: const pw.TextStyle(
                    fontSize: 9,
                    color: PdfColors.grey700,
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );

    final bytes = await doc.save();
    await Printing.sharePdf(
      bytes: bytes,
      filename: 'Nota_Venta_TodoClick_Orden_$ordenId.pdf',
    );
  }
}