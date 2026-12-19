import 'package:supabase_flutter/supabase_flutter.dart' hide Provider;
import '/flutter_flow/flutter_flow_util.dart';

export 'database/database.dart';

String _kSupabaseUrl = 'https://ixfrmsbzuvilntgiokdz.supabase.co';
String _kSupabaseAnonKey =
    'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6Iml4ZnJtc2J6dXZpbG50Z2lva2R6Iiwicm9sZSI6ImFub24iLCJpYXQiOjE3ODU1NjQyNDIsImV4cCI6MjEwMTE0MDI0Mn0.TLFQUDmJuCNQ60Phjkqrysdt6uRbZlW5342wqsbiSyY';

class SupaFlow {
  SupaFlow._();

  static SupaFlow? _instance;
  static SupaFlow get instance => _instance ??= SupaFlow._();

  final _supabase = Supabase.instance.client;
  static SupabaseClient get client => instance._supabase;

  static const _useSupabaseBackend =
      bool.fromEnvironment('USE_SUPABASE_BACKEND', defaultValue: false);

  static Future initialize() => Supabase.initialize(
        url: _useSupabaseBackend
            ? _kSupabaseUrl
            : Uri.base.resolve('/api').toString(),
        headers: {
          'X-Client-Info': 'flutterflow',
        },
        anonKey: _useSupabaseBackend ? _kSupabaseAnonKey : 'coremine-replit',
        debug: false,
        authOptions:
            FlutterAuthClientOptions(authFlowType: AuthFlowType.implicit),
      );
}
