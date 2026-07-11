import 'lib/main.dart';
void main() async {
  print("Initializing DB...");
  await DatabaseManager().initDatabase();
  final provider = AppDataProvider();
  
  try {
    final conn = DatabaseManager().connection!;
    var results = await conn.query('SELECT username, role FROM users');
    for (var row in results) {
      print("DB User: \${row['username']} | Role: \${row['role']}");
    }
  } catch (e, stacktrace) {
    print("Error during test: \$e");
  }
}
