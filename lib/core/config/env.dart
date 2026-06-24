import 'package:flutter_dotenv/flutter_dotenv.dart';

/// Reads secrets/config from the gitignored `.env` file (see `.env.example`
/// for the required keys). Call [Env.load] once before `runApp`.
class Env {
  Env._();

  static Future<void> load() => dotenv.load();

  static String get supabaseUrl => _require('SUPABASE_URL');
  static String get supabaseAnonKey => _require('SUPABASE_ANON_KEY');
  static String get googleMapsApiKey => _require('GOOGLE_MAPS_API_KEY');

  static String _require(String key) {
    final value = dotenv.env[key];
    if (value == null || value.isEmpty) {
      throw StateError(
        'Missing $key — copy .env.example to .env and fill in the value.',
      );
    }
    return value;
  }
}
