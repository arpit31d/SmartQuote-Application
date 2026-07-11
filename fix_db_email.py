import re

with open('lib/main.dart', 'r') as f:
    code = f.read()

# 1. Add missing imports
imports = """
import 'package:mysql1/mysql1.dart';
import 'package:mailer/mailer.dart';
import 'package:mailer/smtp_server.dart';
"""
if "import 'package:mysql1/mysql1.dart';" not in code:
    code = code.replace("import 'package:http/http.dart' as http;", "import 'package:http/http.dart' as http;" + imports)

# 2. Add DatabaseManager class before void main()
db_manager = """
class DatabaseManager {
  static final DatabaseManager _instance = DatabaseManager._internal();
  factory DatabaseManager() => _instance;
  DatabaseManager._internal();

  MySqlConnection? _connection;

  Future<void> initDatabase() async {
    try {
      final settings = ConnectionSettings(
        host: 'localhost',
        port: 3306,
        user: 'root',
        password: 'Ar#310103',
      );
      
      final initialConn = await MySqlConnection.connect(settings);
      await initialConn.query('CREATE DATABASE IF NOT EXISTS smart_quote_db');
      await initialConn.close();

      final dbSettings = ConnectionSettings(
        host: 'localhost',
        port: 3306,
        user: 'root',
        password: 'Ar#310103',
        db: 'smart_quote_db',
      );
      _connection = await MySqlConnection.connect(dbSettings);
      print("Database connection and creation successful.");

      await _createTables();
    } catch (e) {
      print("Database Initialization Error: $e");
    }
  }

  Future<void> _createTables() async {
    if (_connection == null) return;
    
    await _connection!.query('''
      CREATE TABLE IF NOT EXISTS users (
        username VARCHAR(255) PRIMARY KEY,
        password VARCHAR(255),
        role VARCHAR(50)
      )
    ''');
    
    await _connection!.query('''
      CREATE TABLE IF NOT EXISTS message_history (
        id INT AUTO_INCREMENT PRIMARY KEY,
        salesperson_id VARCHAR(255),
        message TEXT,
        created_at DATETIME
      )
    ''');

    await _connection!.query("INSERT IGNORE INTO users (username, password, role) VALUES ('admin', 'admin123', 'manager')");
    await _connection!.query("INSERT IGNORE INTO users (username, password, role) VALUES ('sales', 'sales123', 'salesperson')");

    await _connection!.query('''
      CREATE TABLE IF NOT EXISTS clients (
        id VARCHAR(255) PRIMARY KEY,
        name VARCHAR(255),
        type VARCHAR(50),
        region VARCHAR(100),
        email VARCHAR(255),
        phone VARCHAR(50)
      )
    ''');
    
    await _connection!.query('''
      CREATE TABLE IF NOT EXISTS products (
        id VARCHAR(255) PRIMARY KEY,
        name VARCHAR(255),
        base_price DOUBLE,
        gst_rate DOUBLE
      )
    ''');
    
    await _connection!.query('''
      CREATE TABLE IF NOT EXISTS quotations (
        id VARCHAR(255) PRIMARY KEY,
        client_id VARCHAR(255),
        date DATETIME,
        ai_note TEXT,
        status VARCHAR(50),
        total_amount DOUBLE
      )
    ''');
    print("Tables created successfully.");
  }
  
  MySqlConnection? get connection => _connection;
}
"""
if 'class DatabaseManager' not in code:
    code = code.replace("void main() {", db_manager + "\nvoid main() {\n  WidgetsFlutterBinding.ensureInitialized();\n  DatabaseManager().initDatabase();")

# 3. Add send email to AppDataProvider
send_email = """
  Future<void> _sendAutomaticEmail(String recipient, String subject, String textBody) async {
    String username = 'arpitdxt48@gmail.com';
    String password = 'ingclkyrommrlbgo';

    final smtpServer = gmail(username, password);
    final message = Message()
      ..from = Address(username, 'Smart Quote AI')
      ..recipients.add(recipient)
      ..subject = subject
      ..text = textBody;

    try {
      await send(message, smtpServer);
      print('Message sent automatically to $recipient');
    } on MailerException catch (e) {
      print('Message not sent. \\n${e.toString()}');
    }
  }

"""
if '_sendAutomaticEmail' not in code:
    code = code.replace("  String? _encodeQueryParameters(", send_email + "  String? _encodeQueryParameters(")
    code = code.replace("saveMessageToHistory(fullMessage);", "_sendAutomaticEmail(quote.client.email, 'Quotation #${quote.id}', fullMessage);\n    saveMessageToHistory(fullMessage);")

with open('lib/main.dart', 'w') as f:
    f.write(code)

