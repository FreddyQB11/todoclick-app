import 'package:supabase_flutter/supabase_flutter.dart';

class ConfiguracionSupabase {
  static const String urlSupabase = 'https://lgmimactyheetbcirzfs.supabase.co';
  static const String llavePublica = 'sb_publishable_FAp-iiYjmQKVWldL6f1OZg_jMuYv5Cz';

  static Future<void> inicializar() async {
    await Supabase.initialize(
      url: urlSupabase,
      anonKey: llavePublica,
    );
  }

  static SupabaseClient get cliente => Supabase.instance.client;
}