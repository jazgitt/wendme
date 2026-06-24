import 'package:supabase_flutter/supabase_flutter.dart';

/// Thin wrapper around the Supabase client.
///
/// Repository implementations depend on this rather than calling
/// `Supabase.instance.client` directly, so the backend choice could still
/// change later without touching `domain/` or `presentation/` code.
class ApiClient {
  const ApiClient(this.supabase);

  final SupabaseClient supabase;
}
