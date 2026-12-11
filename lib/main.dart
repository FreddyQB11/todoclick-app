import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'modulos/carrito/proveedores/proveedor_carrito.dart';
import 'nucleo/configuracion/configuracion_supabase.dart';
import 'nucleo/rutas/enrutador_app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await ConfiguracionSupabase.inicializar();
  runApp(
    ChangeNotifierProvider(
      create: (_) => ProveedorCarrito(),
      child: const TodoClickApp(),
    ),
  );
}

class TodoClickApp extends StatelessWidget {
  const TodoClickApp({super.key});

  @override
  Widget build(BuildContext context) {
    const Color azulKlein = Color(0xFF0033AA);
    const Color blancoTiza = Color(0xFFF6F5F2);
    const Color naranjaPapaya = Color(0xFFFF7711);

    return MaterialApp.router(
      title: 'TodoClick',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        scaffoldBackgroundColor: blancoTiza,
        textTheme:
            GoogleFonts.poppinsTextTheme(ThemeData.light().textTheme).copyWith(
          titleLarge: GoogleFonts.poppins(fontWeight: FontWeight.bold),
          headlineMedium: GoogleFonts.poppins(
              fontWeight: FontWeight.w800, letterSpacing: -0.5),
        ),
        colorScheme: ColorScheme.fromSeed(
          seedColor: azulKlein,
          primary: azulKlein,
          secondary: naranjaPapaya,
          surface: Colors.white,
          error: const Color(0xFFE53935),
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: azulKlein,
          foregroundColor: Colors.white,
          elevation: 0,
          scrolledUnderElevation: 0,
        ),
        cardTheme: CardThemeData(
          color: Colors.white,
          elevation: 0,
          margin: EdgeInsets.zero,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: Colors.grey.shade200, width: 1),
          ),
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            backgroundColor: azulKlein,
            foregroundColor: Colors.white,
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
          ),
        ),
        chipTheme: ChipThemeData(
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(30)),
          side: BorderSide(color: Colors.grey.shade300),
          backgroundColor: Colors.white,
          selectedColor: azulKlein,
          secondarySelectedColor: azulKlein,
          checkmarkColor: Colors.white,
          labelStyle: const TextStyle(
            color: Colors.black87,
            fontWeight: FontWeight.w600,
          ),
          secondaryLabelStyle: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.bold,
          ),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: Colors.white,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide(color: Colors.grey.shade300, width: 1.5),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide(color: Colors.grey.shade200, width: 1.5),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: azulKlein, width: 2),
          ),
        ),
      ),
      routerConfig: enrutadorApp,
    );
  }
}