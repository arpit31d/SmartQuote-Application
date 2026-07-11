import 'package:mysql1/mysql1.dart';

void main() async {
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
    var connection = await MySqlConnection.connect(dbSettings);
    print("Database connection and creation successful.");

    await connection.query('''
      CREATE TABLE IF NOT EXISTS users (
        username VARCHAR(255) PRIMARY KEY,
        password VARCHAR(255),
        role VARCHAR(50),
        email_config VARCHAR(255) NULL,
        google_app_pass VARCHAR(255) NULL
      ) CHARSET=utf8
    ''');

    await connection.query('''
      CREATE TABLE IF NOT EXISTS message_history (
        id INT AUTO_INCREMENT PRIMARY KEY,
        salesperson_id VARCHAR(255),
        message TEXT,
        created_at DATETIME
      )
    ''');

    await connection.query('''
      CREATE TABLE IF NOT EXISTS manager_messages (
        id INT AUTO_INCREMENT PRIMARY KEY,
        manager_id VARCHAR(255),
        employee_id VARCHAR(255),
        type VARCHAR(50),
        content TEXT,
        created_at DATETIME
      )
    ''');

    await connection.query('''
      CREATE TABLE IF NOT EXISTS signup_requests (
        id INT AUTO_INCREMENT PRIMARY KEY,
        username VARCHAR(255),
        password VARCHAR(255),
        role_requested VARCHAR(50),
        status VARCHAR(50) DEFAULT 'pending',
        created_at DATETIME
      )
    ''');

    await connection.query('''
      CREATE TABLE IF NOT EXISTS client_conversations (
        id INT AUTO_INCREMENT PRIMARY KEY,
        client_id VARCHAR(255),
        employee_id VARCHAR(255),
        summary TEXT,
        created_at DATETIME
      )
    ''');

    await connection.query(
      "INSERT IGNORE INTO users (username, password, role) VALUES ('admin', 'admin123', 'manager')",
    );
    await connection.query(
      "INSERT IGNORE INTO users (username, password, role) VALUES ('sales', 'sales123', 'employee')",
    );
    await connection.query(
      "INSERT IGNORE INTO users (username, password, role) VALUES ('bot', 'bot123', 'bot_manager')",
    );
    await connection.query(
      "INSERT IGNORE INTO users (username, password, role) VALUES ('dev', 'dev123', 'dev_team')",
    );

    await connection.query('''
      CREATE TABLE IF NOT EXISTS clients (
        id VARCHAR(255) PRIMARY KEY,
        name VARCHAR(255),
        type VARCHAR(50),
        region VARCHAR(100),
        email VARCHAR(255),
        phone VARCHAR(50),
        gst VARCHAR(50) NULL,
        pan VARCHAR(50) NULL,
        client_scale VARCHAR(50) NULL,
        priority VARCHAR(50) NULL,
        industry VARCHAR(100) NULL,
        years_in_business INT NULL
      )
    ''');

    await connection.query('''
      CREATE TABLE IF NOT EXISTS products (
        id VARCHAR(255) PRIMARY KEY,
        name VARCHAR(255),
        description TEXT NULL,
        category VARCHAR(100) NULL,
        base_price DOUBLE,
        gst_rate DOUBLE,
        other_taxes_rate DOUBLE,
        charges_rate DOUBLE
      )
    ''');

    await connection.query('''
      CREATE TABLE IF NOT EXISTS tone_prompts (
        id INT AUTO_INCREMENT PRIMARY KEY,
        salesperson_id VARCHAR(255),
        prompt TEXT,
        created_at DATETIME
      )
    ''');

    await connection.query('''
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
    await connection.close();
  } catch (e) {
    print("Error: $e");
  }
}
