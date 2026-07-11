import 'package:mysql1/mysql1.dart';

void main() async {
  final settings = ConnectionSettings(
    host: 'localhost',
    port: 3306,
    user: 'root',
    password: 'Ar#310103',
    db: 'smart_quote_db',
  );
  var conn = await MySqlConnection.connect(settings);
  try {
    String username = "real_test_manager";
    String password = "pwd";
    String roleStr = "manager";
    
    String u = username.replaceAll("'", "''");
    String p = password.replaceAll("'", "''");
    String r = roleStr.replaceAll("'", "''");
    
    await conn.query(
      "INSERT INTO users (username, password, role) VALUES ('\$u', '\$p', '\$r')"
    );
    print("Creation successful!");
    
    var res = await conn.query("SELECT * FROM users WHERE username = '\$u'");
    for (var row in res) {
      print("Found: \${row['username']} - \${row['role']}");
    }
  } catch (e, st) {
    print("Error: \$e");
    print(st);
  } finally {
    await conn.close();
  }
}
