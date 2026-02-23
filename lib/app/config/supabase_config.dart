class SupabaseConfig {
  // Prefer passing these via:
  // flutter run --dart-define=SUPABASE_URL=... --dart-define=SUPABASE_ANON_KEY=...
  static const url = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: 'https://bwgrvzpxpogdnxnnvqge.supabase.co',
  );

  static const anonKey = String.fromEnvironment(
    'SUPABASE_ANON_KEY',
    defaultValue:
        'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImJ3Z3J2enB4cG9nZG54bm52cWdlIiwicm9sZSI6ImFub24iLCJpYXQiOjE3NzE2ODY4MDYsImV4cCI6MjA4NzI2MjgwNn0.APqA3rfK9BG-RFxV9iomaYHxzkj-Qrsr9c0cDvf7o84',
  );
}
