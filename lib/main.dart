import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import 'package:http/http.dart' as http;
import 'package:mysql1/mysql1.dart';
import 'package:mailer/mailer.dart';
import 'package:mailer/smtp_server.dart';

import 'package:url_launcher/url_launcher.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:shared_preferences/shared_preferences.dart';

class AppConfig {
  static const String geminiApiKey = "AIzaSyCKuVxD6HbO1WGSITcpKikmeiNyR5QxeTo";
  static const String geminiUrl =
      "https://generativelanguage.googleapis.com/v1beta/models/gemini-flash-latest:generateContent";
  static const String senderWhatsApp = "+91-7522959543";
}

class DatabaseManager {
  static final DatabaseManager _instance = DatabaseManager._internal();
  factory DatabaseManager() => _instance;
  DatabaseManager._internal();

  MySqlConnection? _connection;

  Future<void> initDatabase() async {
    if (kIsWeb) {
      print("Running on Web: MySQL TCP connections are not supported. Using local memory mock data.");
      return;
    }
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
        role VARCHAR(50),
        email_config VARCHAR(255) NULL,
        google_app_pass VARCHAR(255) NULL
      ) CHARSET=utf8
    ''');

    await _connection!.query('''
      CREATE TABLE IF NOT EXISTS message_history (
        id INT AUTO_INCREMENT PRIMARY KEY,
        salesperson_id VARCHAR(255),
        message TEXT,
        created_at DATETIME
      )
    ''');

    await _connection!.query('''
      CREATE TABLE IF NOT EXISTS manager_messages (
        id INT AUTO_INCREMENT PRIMARY KEY,
        manager_id VARCHAR(255),
        employee_id VARCHAR(255),
        type VARCHAR(50),
        content TEXT,
        created_at DATETIME
      )
    ''');

    await _connection!.query('''
      CREATE TABLE IF NOT EXISTS signup_requests (
        id INT AUTO_INCREMENT PRIMARY KEY,
        username VARCHAR(255),
        password VARCHAR(255),
        role_requested VARCHAR(50),
        status VARCHAR(50) DEFAULT 'pending',
        created_at DATETIME
      )
    ''');

    await _connection!.query('''
      CREATE TABLE IF NOT EXISTS client_conversations (
        id INT AUTO_INCREMENT PRIMARY KEY,
        client_id VARCHAR(255),
        employee_id VARCHAR(255),
        summary TEXT,
        created_at DATETIME
      )
    ''');

    await _connection!.query(
      "INSERT IGNORE INTO users (username, password, role) VALUES ('admin', 'admin123', 'admin')",
    );
    await _connection!.query(
      "INSERT IGNORE INTO users (username, password, role) VALUES ('manager', 'manager123', 'manager')",
    );
    await _connection!.query(
      "INSERT IGNORE INTO users (username, password, role) VALUES ('user', 'user123', 'employee')",
    );
    await _connection!.query(
      "INSERT IGNORE INTO users (username, password, role) VALUES ('bot', 'bot123', 'bot_manager')",
    );
    await _connection!.query(
      "INSERT IGNORE INTO users (username, password, role) VALUES ('dev', 'dev123', 'dev_team')",
    );

    await _connection!.query('''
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

    await _connection!.query('''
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

    await _connection!.query('''
      CREATE TABLE IF NOT EXISTS tone_prompts (
        id INT AUTO_INCREMENT PRIMARY KEY,
        salesperson_id VARCHAR(255),
        prompt TEXT,
        created_at DATETIME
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

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await DatabaseManager().initDatabase();
  runApp(
    MultiProvider(
      providers: [ChangeNotifierProvider(create: (_) => AppDataProvider())],
      child: const SmartQuoteApp(),
    ),
  );
}

class SmartQuoteApp extends StatelessWidget {
  const SmartQuoteApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Smart Quote AI',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF3F51B5),
          secondary: const Color(0xFFFF4081),
        ),
        useMaterial3: true,
        scaffoldBackgroundColor: Colors.grey[50],
        cardTheme: const CardThemeData(
          elevation: 2,
          margin: EdgeInsets.symmetric(vertical: 6, horizontal: 12),
        ),
      ),
      home: Consumer<AppDataProvider>(
        builder: (context, provider, child) {
          return provider.currentUser == null
              ? const LoginScreen()
              : const MainNavigationShell();
        },
      ),
    );
  }
}

enum UserRole { admin, manager, employee, botManager, devTeam }

class User {
  final String username;
  final String password;
  final UserRole role;
  String? emailConfig;
  String? googleAppPass;
  String? twilioSid;
  String? twilioAuth;
  String? twilioPhone;
  double maxDiscountLimit;

  User(this.username, this.password, this.role, {this.emailConfig, this.googleAppPass, this.twilioSid, this.twilioAuth, this.twilioPhone, this.maxDiscountLimit = 15.0});
}

enum ClientType { retailer, distributor, sme }

enum CampaignChannel { email, sms, whatsapp }

class Client {
  final String id;
  final String name;
  final ClientType type;
  final String region;
  final String email;
  final String phone;
  final String? gst;
  final String? pan;
  final String? clientScale;
  final String? priority;
  final String? industry;
  final int? yearsInBusiness;
  final Map<String, bool> aiFields;
  final Map<String, String> customFields;

  Client({
    required this.id,
    required this.name,
    required this.type,
    required this.region,
    required this.email,
    required this.phone,
    this.gst,
    this.pan,
    this.clientScale,
    this.priority,
    this.industry,
    this.yearsInBusiness,
    Map<String, bool>? aiFields,
    Map<String, String>? customFields,
  }) : aiFields = aiFields ?? {'gst': false, 'pan': false, 'clientScale': true, 'priority': true, 'industry': true, 'yearsInBusiness': true},
       customFields = customFields ?? {};
}

class Product {
  final String id;
  final String name;
  final String? description;
  final String? category;
  final double basePrice;
  final double gstRate;
  final double otherTaxesRate;
  final double chargesRate;
  final Map<String, String> customFields;

  Product({
    required this.id,
    required this.name,
    this.description,
    this.category,
    required this.basePrice,
    required this.gstRate,
    this.otherTaxesRate = 0.0,
    this.chargesRate = 0.0,
    Map<String, String>? customFields,
  }) : customFields = customFields ?? {};
}

class CustomFieldDefinition {
  String key;
  String label;
  String fieldType;
  bool required;
  bool isDefault;

  CustomFieldDefinition({
    required this.key,
    required this.label,
    this.fieldType = 'text',
    this.required = false,
    this.isDefault = false,
  });

  Map<String, dynamic> toJson() => {
    'key': key, 'label': label, 'fieldType': fieldType,
    'required': required, 'isDefault': isDefault,
  };

  factory CustomFieldDefinition.fromJson(Map<String, dynamic> json) =>
    CustomFieldDefinition(
      key: json['key'], label: json['label'],
      fieldType: json['fieldType'] ?? 'text',
      required: json['required'] ?? false,
      isDefault: json['isDefault'] ?? false,
    );
}

class QuotationItem {
  final Product product;
  int quantity;
  double discountPercent;

  QuotationItem({
    required this.product,
    this.quantity = 1,
    this.discountPercent = 0.0,
  });

  double get unitPrice => product.basePrice;
  double get total => (unitPrice * quantity) * (1 - discountPercent / 100);
  double get itemGstAmount => total * (product.gstRate / 100);
  double get itemOtherTaxes => total * (product.otherTaxesRate / 100);
  double get itemCharges => total * (product.chargesRate / 100);
  double get finalTotal => total + itemGstAmount + itemOtherTaxes + itemCharges;
}

class Quotation {
  final String id;
  final Client client;
  final List<QuotationItem> items;
  final DateTime date;
  final String aiGeneratedNote;
  String status;

  Quotation({
    required this.id,
    required this.client,
    required this.items,
    required this.date,
    required this.aiGeneratedNote,
    this.status = 'Draft',
  });

  double get subtotal => items.fold(0, (sum, item) => sum + item.total);
  double get gstAmount => items.fold(0, (sum, item) => sum + item.itemGstAmount);
  double get otherTaxesAmount => items.fold(0, (sum, item) => sum + item.itemOtherTaxes);
  double get chargesAmount => items.fold(0, (sum, item) => sum + item.itemCharges);
  double get totalAmount => items.fold(0, (sum, item) => sum + item.finalTotal);
}

class Campaign {
  final String id;
  final String quotationId;
  final String clientName;
  final String clientPhone;
  final String message;
  final CampaignChannel channel;
  final DateTime scheduledAt;
  String status;
  final Quotation quotationRef;

  Campaign({
    required this.id,
    required this.quotationId,
    required this.clientName,
    required this.clientPhone,
    required this.message,
    required this.channel,
    required this.scheduledAt,
    required this.quotationRef,
    this.status = 'Scheduled',
  });
}

class AppDataProvider extends ChangeNotifier {
  User? currentUser;

  List<User> _mockUsers = [];
  List<Map<String, dynamic>> _mockManagerMessages = [];
  List<Map<String, dynamic>> _mockSignupRequests = [];
  List<Map<String, dynamic>> _mockClientConversations = [];
  List<Map<String, dynamic>> _mockDiscountRequests = [];

  Timer? _campaignTimer;

  AppDataProvider() {
    _loadPrefs();
    _startCampaignTimer();
  }

  void _startCampaignTimer() {
    _campaignTimer = Timer.periodic(const Duration(minutes: 1), (timer) {
      _processScheduledCampaigns();
    });
  }

  Future<void> _processScheduledCampaigns() async {
    final now = DateTime.now();
    bool updated = false;

    for (var c in _campaigns) {
      if (c.status == 'Scheduled' && now.isAfter(c.scheduledAt)) {
        c.status = 'Processing';
        updated = true;
        notifyListeners();

        try {
          if (c.channel == CampaignChannel.email) {
            final pdfData = await generatePdf(c.quotationRef);
            String email = c.quotationRef.client.email;
            final success = await _sendAutomaticEmail(
              email,
              'Quotation #${c.quotationId}',
              c.message,
              pdfAttachment: pdfData,
              attachmentName: 'Quotation_${c.quotationId}.pdf',
            );
            c.status = success ? 'Sent' : 'Failed';
          } else if (c.channel == CampaignChannel.whatsapp) {
            final success = await _sendTwilioWhatsApp(c.clientPhone, c.message);
            c.status = success ? 'Sent' : 'Failed';
          } else if (c.channel == CampaignChannel.sms) {
            final success = await _sendTwilioSMS(c.clientPhone, c.message);
            c.status = success ? 'Sent' : 'Failed';
          }
        } catch (e) {
          print('Campaign process error: $e');
          c.status = 'Failed';
        }
        updated = true;
      }
    }
    if (updated) notifyListeners();
  }

  Future<void> _loadPrefs() async {
    if (!kIsWeb) return;
    final prefs = await SharedPreferences.getInstance();
    
    final usersStr = prefs.getString('mock_users');
    if (usersStr != null) {
      final List decoded = jsonDecode(usersStr);
      _mockUsers = decoded.map((u) {
        UserRole r = UserRole.values.firstWhere((e) => e.name == u['role'], orElse: () => UserRole.employee);
        return User(u['username'], u['password'], r, emailConfig: u['emailConfig'], googleAppPass: u['googleAppPass'], twilioSid: u['twilioSid'], twilioAuth: u['twilioAuth'], twilioPhone: u['twilioPhone'], maxDiscountLimit: (u['maxDiscountLimit'] ?? 15.0).toDouble());
      }).toList();
    } else {
      _mockUsers = [
        User('admin', 'admin123', UserRole.admin),
        User('manager', 'manager123', UserRole.manager),
        User('user', 'user123', UserRole.employee),
        User('bot', 'bot123', UserRole.botManager),
        User('dev', 'dev123', UserRole.devTeam),
      ];
      _saveUsers();
    }

    final msgsStr = prefs.getString('mock_messages');
    if (msgsStr != null) {
      _mockManagerMessages = List<Map<String, dynamic>>.from(jsonDecode(msgsStr));
    }

    final signupsStr = prefs.getString('mock_signups');
    if (signupsStr != null) {
      _mockSignupRequests = List<Map<String, dynamic>>.from(jsonDecode(signupsStr));
    }

    final convosStr = prefs.getString('mock_convos');
    if (convosStr != null) {
      _mockClientConversations = List<Map<String, dynamic>>.from(jsonDecode(convosStr));
    }

    final discReqStr = prefs.getString('mock_disc_reqs');
    if (discReqStr != null) {
      _mockDiscountRequests = List<Map<String, dynamic>>.from(jsonDecode(discReqStr));
    }

    final clientFieldStr = prefs.getString('client_field_defs');
    if (clientFieldStr != null) {
      _clientFieldDefs = (jsonDecode(clientFieldStr) as List).map((j) => CustomFieldDefinition.fromJson(j)).toList();
    }
    final productFieldStr = prefs.getString('product_field_defs');
    if (productFieldStr != null) {
      _productFieldDefs = (jsonDecode(productFieldStr) as List).map((j) => CustomFieldDefinition.fromJson(j)).toList();
    }

    notifyListeners();
  }

  Future<void> _saveUsers() async {
    final prefs = await SharedPreferences.getInstance();
    final encoded = _mockUsers.map((u) => {
      'username': u.username, 
      'password': u.password, 
      'role': u.role.name,
      'emailConfig': u.emailConfig,
      'googleAppPass': u.googleAppPass,
      'twilioSid': u.twilioSid,
      'twilioAuth': u.twilioAuth,
      'twilioPhone': u.twilioPhone,
      'maxDiscountLimit': u.maxDiscountLimit,
    }).toList();
    await prefs.setString('mock_users', jsonEncode(encoded));
  }

  Future<void> _saveMessages() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('mock_messages', jsonEncode(_mockManagerMessages));
  }

  Future<void> _saveSignups() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('mock_signups', jsonEncode(_mockSignupRequests));
  }

  Future<void> _saveConvos() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('mock_convos', jsonEncode(_mockClientConversations));
  }

  Future<void> _saveDiscountRequests() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('mock_disc_reqs', jsonEncode(_mockDiscountRequests));
  }

  Future<bool> login(String username, String password) async {
    if (kIsWeb) {
      for (var user in _mockUsers) {
        if (user.username == username && user.password == password) {
          currentUser = user;
          notifyListeners();
          return true;
        }
      }
      return false;
    }

    final conn = DatabaseManager().connection;
    if (conn == null) return false;
    String u = username.replaceAll("'", "''");
    String p = password.replaceAll("'", "''");
    var results = await conn.query(
      "SELECT role, email_config, google_app_pass FROM users WHERE username = '$u' AND password = '$p'"
    );
    if (results.isNotEmpty) {
      String roleStr = results.first['role'].toString();
      String? emailConf = results.first['email_config']?.toString();
      String? googlePass = results.first['google_app_pass']?.toString();
      
      UserRole role;
      if (roleStr == 'admin') {
        role = UserRole.admin;
      } else if (roleStr == 'manager') {
        role = UserRole.manager;
      } else if (roleStr == 'bot_manager') {
        role = UserRole.botManager;
      } else if (roleStr == 'dev_team') {
        role = UserRole.devTeam;
      } else {
        role = UserRole.employee;
      }
      currentUser = User(username, password, role, emailConfig: emailConf, googleAppPass: googlePass);
      notifyListeners();
      return true;
    }
    return false;
  }

  void logout() {
    currentUser = null;
    notifyListeners();
  }

  Future<List<User>> getUsersByRole(UserRole role) async {
    String roleStr = role.name;
    if (role == UserRole.botManager) roleStr = 'bot_manager';
    if (role == UserRole.devTeam) roleStr = 'dev_team';
    if (kIsWeb) return _mockUsers.where((u) => u.role == role).toList();
    final conn = DatabaseManager().connection;
    if (conn == null) return [];
    String r = roleStr.replaceAll("'", "''");
    var results = await conn.query(
      "SELECT username, password, email_config, google_app_pass FROM users WHERE role = '$r'"
    );
    return results
        .map(
          (row) => User(
            row['username'].toString(),
            row['password'].toString(),
            role,
            emailConfig: row['email_config']?.toString(),
            googleAppPass: row['google_app_pass']?.toString(),
          ),
        )
        .toList();
  }

  Future<String?> createUser(String username, String password, UserRole role) async {
    String roleStr = role.name;
    if (role == UserRole.botManager) roleStr = 'bot_manager';
    if (role == UserRole.devTeam) roleStr = 'dev_team';
    if (kIsWeb) {
      if (_mockUsers.any((u) => u.username == username)) {
        return "User already exists";
      }
      _mockUsers.add(User(username, password, role));
      await _saveUsers();
      notifyListeners();
      return null;
    }
    final conn = DatabaseManager().connection;
    if (conn == null) return "No database connection";
    try {
      String u = username.replaceAll("'", "''");
      String p = password.replaceAll("'", "''");
      String r = roleStr.replaceAll("'", "''");
      await conn.query(
        "INSERT INTO users (username, password, role) VALUES ('$u', '$p', '$r')"
      );
      return null;
    } catch (e) {
      return e.toString();
    }
  }

  Future<void> sendManagerMessage(String employeeId, String type, String content) async {
    if (kIsWeb) {
      if (currentUser == null) return;
      _mockManagerMessages.add({
        'id': _mockManagerMessages.length + 1,
        'manager_id': currentUser!.username,
        'employee_id': employeeId,
        'type': type,
        'content': content,
        'created_at': DateTime.now().toIso8601String(),
      });
      await _saveMessages();
      notifyListeners();
      return;
    }
    final conn = DatabaseManager().connection;
    if (conn == null || currentUser == null) return;
    String empEsc = employeeId.replaceAll("'", "''");
    String typeEsc = type.replaceAll("'", "''");
    String contentEsc = content.replaceAll("'", "''");
    String timeStr = DateTime.now().toUtc().toIso8601String().replaceAll('T', ' ').substring(0, 19);
    String u = currentUser!.username.replaceAll("'", "''");
    await conn.query(
      "INSERT INTO manager_messages (manager_id, employee_id, type, content, created_at) VALUES ('$u', '$empEsc', '$typeEsc', '$contentEsc', '$timeStr')"
    );
  }

  Future<List<Map<String, dynamic>>> getManagerMessages({String? type, String? employeeId}) async {
    if (kIsWeb) {
      var msgs = _mockManagerMessages.where((m) {
        if (type != null && m['type'] != type) return false;
        if (employeeId != null && m['employee_id'] != employeeId) return false;
        return true;
      }).toList();
      msgs.sort((a, b) => b['created_at'].compareTo(a['created_at']));
      return msgs;
    }
    final conn = DatabaseManager().connection;
    if (conn == null) return [];
    
    String query = 'SELECT * FROM manager_messages WHERE 1=1';
    
    if (type != null) {
      String t = type.replaceAll("'", "''");
      query += " AND type = '$t'";
    }
    if (employeeId != null) {
      String e = employeeId.replaceAll("'", "''");
      query += " AND employee_id = '$e'";
    }
    
    query += ' ORDER BY created_at DESC';
    var results = await conn.query(query);
    
    return results.map((row) => {
      'id': row['id'],
      'manager_id': row['manager_id'].toString(),
      'employee_id': row['employee_id'].toString(),
      'type': row['type'].toString(),
      'content': row['content'].toString(),
      'created_at': row['created_at'],
    }).toList();
  }

  Future<void> updateUserProfile(String email, String appPass, {String? twilioSid, String? twilioAuth, String? twilioPhone}) async {
    if (currentUser == null) return;
    currentUser!.emailConfig = email;
    currentUser!.googleAppPass = appPass;
    currentUser!.twilioSid = twilioSid;
    currentUser!.twilioAuth = twilioAuth;
    currentUser!.twilioPhone = twilioPhone;
    if (kIsWeb) {
      final idx = _mockUsers.indexWhere((u) => u.username == currentUser!.username);
      if (idx != -1) {
        _mockUsers[idx].emailConfig = email;
        _mockUsers[idx].googleAppPass = appPass;
        _mockUsers[idx].twilioSid = twilioSid;
        _mockUsers[idx].twilioAuth = twilioAuth;
        _mockUsers[idx].twilioPhone = twilioPhone;
        await _saveUsers();
      }
      notifyListeners();
      return;
    }
    final conn = DatabaseManager().connection;
    if (conn == null) return;
    String e = email.replaceAll("'", "''");
    String g = appPass.replaceAll("'", "''");
    String u = currentUser!.username.replaceAll("'", "''");
    await conn.query("UPDATE users SET email_config = '$e', google_app_pass = '$g' WHERE username = '$u'");
    notifyListeners();
  }

  Future<void> deleteManagerMessage(int id) async {
    if (kIsWeb) {
      _mockManagerMessages.removeWhere((m) => m['id'] == id);
      await _saveMessages();
      notifyListeners();
      return;
    }
    final conn = DatabaseManager().connection;
    if (conn == null) return;
    await conn.query("DELETE FROM manager_messages WHERE id = $id");
    notifyListeners();
  }

  Future<void> deleteUser(String username) async {
    if (kIsWeb) {
      _mockUsers.removeWhere((u) => u.username == username);
      await _saveUsers();
      notifyListeners();
      return;
    }
    final conn = DatabaseManager().connection;
    if (conn == null) return;
    String u = username.replaceAll("'", "''");
    await conn.query("DELETE FROM users WHERE username = '$u'");
    notifyListeners();
  }

  Future<void> createSignupRequest(String username, String password, String roleRequested) async {
    if (kIsWeb) {
      _mockSignupRequests.add({
        'id': _mockSignupRequests.length + 1,
        'username': username,
        'password': password,
        'role_requested': roleRequested,
        'status': 'pending',
        'created_at': DateTime.now().toIso8601String(),
      });
      await _saveSignups();
      notifyListeners();
      return;
    }
    final conn = DatabaseManager().connection;
    if (conn == null) return;
    String u = username.replaceAll("'", "''");
    String p = password.replaceAll("'", "''");
    String r = roleRequested.replaceAll("'", "''");
    String timeStr = DateTime.now().toUtc().toIso8601String().replaceAll('T', ' ').substring(0, 19);
    await conn.query(
      "INSERT INTO signup_requests (username, password, role_requested, status, created_at) VALUES ('$u', '$p', '$r', 'pending', '$timeStr')"
    );
  }

  Future<List<Map<String, dynamic>>> getSignupRequests() async {
    if (kIsWeb) return _mockSignupRequests.where((r) => r['status'] == 'pending').toList();
    final conn = DatabaseManager().connection;
    if (conn == null) return [];
    var results = await conn.query("SELECT * FROM signup_requests WHERE status = 'pending' ORDER BY created_at DESC");
    return results.map((row) => {
      'id': row['id'],
      'username': row['username'].toString(),
      'password': row['password'].toString(),
      'role_requested': row['role_requested'].toString(),
      'status': row['status'].toString(),
      'created_at': row['created_at'],
    }).toList();
  }

  Future<void> resolveSignupRequest(int id, bool approve) async {
    String status = approve ? 'approved' : 'denied';
    if (kIsWeb) {
      final idx = _mockSignupRequests.indexWhere((r) => r['id'] == id);
      if (idx != -1) {
        _mockSignupRequests[idx]['status'] = status;
        if (approve) {
          final req = _mockSignupRequests[idx];
          UserRole r = UserRole.values.firstWhere((e) => e.name == req['role_requested'], orElse: () => UserRole.employee);
          await createUser(req['username'].toString(), req['password'].toString(), r);
        }
        await _saveSignups();
        notifyListeners();
      }
      return;
    }
    final conn = DatabaseManager().connection;
    if (conn == null) return;
    await conn.query("UPDATE signup_requests SET status = '$status' WHERE id = $id");
    if (approve) {
      var reqs = await conn.query("SELECT username, password, role_requested FROM signup_requests WHERE id = $id");
      if (reqs.isNotEmpty) {
        String u = reqs.first['username'].toString();
        String p = reqs.first['password'].toString();
        String rStr = reqs.first['role_requested'].toString();
        UserRole r = UserRole.values.firstWhere((e) => e.name == rStr, orElse: () => UserRole.employee);
        await createUser(u, p, r);
      }
    }
    notifyListeners();
  }

  Future<void> addClientConversation(String clientId, String summary) async {
    if (currentUser == null) return;
    if (kIsWeb) {
      _mockClientConversations.add({
        'id': _mockClientConversations.length + 1,
        'client_id': clientId,
        'employee_id': currentUser!.username,
        'summary': summary,
        'created_at': DateTime.now().toIso8601String(),
      });
      await _saveConvos();
      notifyListeners();
      return;
    }
    final conn = DatabaseManager().connection;
    if (conn == null) return;
    String cId = clientId.replaceAll("'", "''");
    String emp = currentUser!.username.replaceAll("'", "''");
    String sum = summary.replaceAll("'", "''");
    String timeStr = DateTime.now().toUtc().toIso8601String().replaceAll('T', ' ').substring(0, 19);
    await conn.query("INSERT INTO client_conversations (client_id, employee_id, summary, created_at) VALUES ('$cId', '$emp', '$sum', '$timeStr')");
    notifyListeners();
  }

  Future<List<Map<String, dynamic>>> getClientConversations(String clientId) async {
    if (kIsWeb) {
      var convos = _mockClientConversations.where((c) => c['client_id'] == clientId).toList();
      convos.sort((a, b) => b['created_at'].compareTo(a['created_at']));
      return convos;
    }
    final conn = DatabaseManager().connection;
    if (conn == null) return [];
    String cId = clientId.replaceAll("'", "''");
    var results = await conn.query("SELECT * FROM client_conversations WHERE client_id = '$cId' ORDER BY created_at DESC");
    return results.map((row) => {
      'id': row['id'],
      'client_id': row['client_id'].toString(),
      'employee_id': row['employee_id'].toString(),
      'summary': row['summary'].toString(),
      'created_at': row['created_at'],
    }).toList();
  }

  final List<String> _mockMessageHistory = [];
  final List<String> _mockTonePrompts = [];

  Future<void> saveMessageToHistory(String message) async {
    if (kIsWeb) {
      _mockMessageHistory.insert(0, message);
      return;
    }
    final conn = DatabaseManager().connection;
    if (conn == null || currentUser == null) return;
    String msgEsc = message.replaceAll("'", "''");
    String timeStr = DateTime.now().toUtc().toIso8601String().replaceAll('T', ' ').substring(0, 19);
    String u = currentUser!.username.replaceAll("'", "''");
    await conn.query(
      "INSERT INTO message_history (salesperson_id, message, created_at) VALUES ('$u', '$msgEsc', '$timeStr')"
    );
  }

  Future<List<String>> getMessageHistory() async {
    if (kIsWeb) {
      return _mockMessageHistory.take(5).toList();
    }
    final conn = DatabaseManager().connection;
    if (conn == null || currentUser == null) return [];
    String u = currentUser!.username.replaceAll("'", "''");
    var results = await conn.query(
      "SELECT message FROM message_history WHERE salesperson_id = '$u' ORDER BY created_at DESC LIMIT 5"
    );
    return results.map((row) => row['message'].toString()).toList();
  }

  Future<void> saveTonePrompt(String prompt) async {
    if (kIsWeb) {
      _mockTonePrompts.insert(0, prompt);
      return;
    }
    final conn = DatabaseManager().connection;
    if (conn == null || currentUser == null) return;
    String promptEsc = prompt.replaceAll("'", "''");
    String timeStr = DateTime.now().toUtc().toIso8601String().replaceAll('T', ' ').substring(0, 19);
    String u = currentUser!.username.replaceAll("'", "''");
    await conn.query(
      "INSERT INTO tone_prompts (salesperson_id, prompt, created_at) VALUES ('$u', '$promptEsc', '$timeStr')"
    );
  }

  Future<List<String>> getTonePrompts() async {
    if (kIsWeb) {
      return _mockTonePrompts.take(5).toList();
    }
    final conn = DatabaseManager().connection;
    if (conn == null || currentUser == null) return [];
    String u = currentUser!.username.replaceAll("'", "''");
    var results = await conn.query(
      "SELECT prompt FROM tone_prompts WHERE salesperson_id = '$u' ORDER BY created_at DESC LIMIT 5"
    );
    return results.map((row) => row['prompt'].toString()).toList();
  }

  final List<Client> _clients = [
    Client(
      id: 'C1',
      name: 'Client C1',
      type: ClientType.sme,
      region: 'Karnataka',
      email: 'arpit31d@proton.me',
      phone: '+917522959543',
    ),
    Client(
      id: 'C2',
      name: 'Client C2',
      type: ClientType.retailer,
      region: 'Mumbai',
      email: 'arpit31d@proton.me',
      phone: '+917522959543',
    ),
  ];

  final List<Product> _products = [
    Product(id: 'P101', name: 'Product 1', basePrice: 15000, gstRate: 18, otherTaxesRate: 0, chargesRate: 2),
    Product(id: 'P102', name: 'Product 2', basePrice: 8000, gstRate: 18, otherTaxesRate: 2, chargesRate: 1),
  ];

  final List<Quotation> _quotations = [];
  final List<Campaign> _campaigns = [];

  List<Client> get clients => _clients;
  List<Product> get products => _products;
  List<Quotation> get quotations => List.from(_quotations.reversed);
  List<Campaign> get campaigns => _campaigns;

  // ===== CUSTOMIZABLE FIELD DEFINITIONS =====
  List<CustomFieldDefinition> _clientFieldDefs = [
    CustomFieldDefinition(key: 'name', label: 'Client Name', required: true, isDefault: true),
    CustomFieldDefinition(key: 'email', label: 'Email', required: true, isDefault: true),
    CustomFieldDefinition(key: 'phone', label: 'Phone', required: true, isDefault: true),
    CustomFieldDefinition(key: 'gst', label: 'GST', isDefault: true),
    CustomFieldDefinition(key: 'pan', label: 'PAN', isDefault: true),
    CustomFieldDefinition(key: 'clientScale', label: 'Client Scale', isDefault: true),
    CustomFieldDefinition(key: 'priority', label: 'Priority', isDefault: true),
    CustomFieldDefinition(key: 'industry', label: 'Industry', isDefault: true),
    CustomFieldDefinition(key: 'yearsInBusiness', label: 'Years in Business', fieldType: 'number', isDefault: true),
  ];
  List<CustomFieldDefinition> _productFieldDefs = [
    CustomFieldDefinition(key: 'name', label: 'Product Name', required: true, isDefault: true),
    CustomFieldDefinition(key: 'basePrice', label: 'Base Price', fieldType: 'number', required: true, isDefault: true),
    CustomFieldDefinition(key: 'gstRate', label: 'GST Percentage', fieldType: 'number', required: true, isDefault: true),
    CustomFieldDefinition(key: 'otherTaxesRate', label: 'Other Taxes Percentage', fieldType: 'number', isDefault: true),
    CustomFieldDefinition(key: 'chargesRate', label: 'Charges Percentage', fieldType: 'number', isDefault: true),
    CustomFieldDefinition(key: 'description', label: 'Description', isDefault: true),
    CustomFieldDefinition(key: 'category', label: 'Category', isDefault: true),
  ];
  List<CustomFieldDefinition> get clientFieldDefs => _clientFieldDefs;
  List<CustomFieldDefinition> get productFieldDefs => _productFieldDefs;

  void addClientFieldDef(CustomFieldDefinition def) { _clientFieldDefs.add(def); _saveFieldDefs(); notifyListeners(); }
  void removeClientFieldDef(String key) { _clientFieldDefs.removeWhere((f) => f.key == key && !f.isDefault); _saveFieldDefs(); notifyListeners(); }
  void updateClientFieldDef(String key, {String? label, String? fType, bool? req}) {
    final idx = _clientFieldDefs.indexWhere((f) => f.key == key);
    if (idx != -1) { if (label != null) _clientFieldDefs[idx].label = label; if (fType != null) _clientFieldDefs[idx].fieldType = fType; if (req != null) _clientFieldDefs[idx].required = req; _saveFieldDefs(); notifyListeners(); }
  }
  void addProductFieldDef(CustomFieldDefinition def) { _productFieldDefs.add(def); _saveFieldDefs(); notifyListeners(); }
  void removeProductFieldDef(String key) { _productFieldDefs.removeWhere((f) => f.key == key && !f.isDefault); _saveFieldDefs(); notifyListeners(); }
  void updateProductFieldDef(String key, {String? label, String? fType, bool? req}) {
    final idx = _productFieldDefs.indexWhere((f) => f.key == key);
    if (idx != -1) { if (label != null) _productFieldDefs[idx].label = label; if (fType != null) _productFieldDefs[idx].fieldType = fType; if (req != null) _productFieldDefs[idx].required = req; _saveFieldDefs(); notifyListeners(); }
  }
  Future<void> _saveFieldDefs() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('client_field_defs', jsonEncode(_clientFieldDefs.map((f) => f.toJson()).toList()));
    await prefs.setString('product_field_defs', jsonEncode(_productFieldDefs.map((f) => f.toJson()).toList()));
  }

  Future<bool> sendTestEmail(String email, String appPass) async {
    final smtpServer = gmail(email, appPass);
    final message = Message()..from = Address(email, 'Smart Quote AI')..recipients.add(email)..subject = 'Smart Quote AI - Test Email'..text = 'This is a test email from Smart Quote AI. Your email configuration is working correctly!';
    try { await send(message, smtpServer); return true; } catch (e) { print('Test email failed: $e'); return false; }
  }
  Future<bool> sendTestSMS(String sid, String auth, String from, String to) async {
    try {
      final url = Uri.parse('https://api.twilio.com/2010-04-01/Accounts/$sid/Messages.json');
      final response = await http.post(url, headers: {'Authorization': 'Basic ${base64Encode(utf8.encode('$sid:$auth'))}'}, body: {'From': from, 'To': to, 'Body': 'Smart Quote AI Test SMS - Config working!'});
      return response.statusCode == 201;
    } catch (e) { print('Test SMS error: $e'); return false; }
  }

  void addClient(Client client) {
    _clients.add(client);
    notifyListeners();
  }

  void removeClient(String clientId) {
    _clients.removeWhere((c) => c.id == clientId);
    notifyListeners();
  }

  void addProduct(Product product) {
    _products.add(product);
    notifyListeners();
  }

  void removeProduct(String productId) {
    _products.removeWhere((p) => p.id == productId);
    notifyListeners();
  }

  double getDiscountLimit(String username) {
    if (kIsWeb) {
      final user = _mockUsers.firstWhere((u) => u.username == username, orElse: () => User('', '', UserRole.employee));
      return user.maxDiscountLimit;
    }
    return 15.0; // default
  }

  Future<void> setDiscountLimit(String username, double limit) async {
    if (kIsWeb) {
      final idx = _mockUsers.indexWhere((u) => u.username == username);
      if (idx != -1) {
        _mockUsers[idx].maxDiscountLimit = limit;
        await _saveUsers();
        notifyListeners();
      }
      return;
    }
  }

  Future<void> requestDiscountApproval({
    required String quoteId,
    required String clientName,
    required double requestedDiscount,
    required double approvedLimit,
    required double totalAmount,
  }) async {
    if (currentUser == null) return;
    final req = {
      'id': DateTime.now().millisecondsSinceEpoch,
      'employee_id': currentUser!.username,
      'quote_id': quoteId,
      'client_name': clientName,
      'requested_discount': requestedDiscount,
      'approved_limit': approvedLimit,
      'total_amount': totalAmount,
      'status': 'pending',
      'created_at': DateTime.now().toIso8601String(),
    };
    if (kIsWeb) {
      _mockDiscountRequests.add(req);
      await _saveDiscountRequests();
      notifyListeners();
      return;
    }
  }

  List<Map<String, dynamic>> getPendingDiscountRequests() {
    return _mockDiscountRequests.where((r) => r['status'] == 'pending').toList();
  }

  Future<void> resolveDiscountRequest(int id, bool approve) async {
    final idx = _mockDiscountRequests.indexWhere((r) => r['id'] == id);
    if (idx == -1) return;
    _mockDiscountRequests[idx]['status'] = approve ? 'approved' : 'denied';

    if (approve) {
      final quoteId = _mockDiscountRequests[idx]['quote_id'];
      final reqDisc = _mockDiscountRequests[idx]['requested_discount'];
      final qIdx = _quotations.indexWhere((q) => q.id == quoteId);
      if (qIdx != -1) {
        for (var item in _quotations[qIdx].items) {
          item.discountPercent = (reqDisc as num).toDouble();
        }
      }
    }

    await _saveDiscountRequests();
    notifyListeners();
  }

  double calculateSmartDiscount(ClientType type) {
    switch (type) {
      case ClientType.distributor:
        return 15.0;
      case ClientType.retailer:
        return 5.0;
      case ClientType.sme:
        return 0.0;
    }
  }

  void markQuoteAsClosed(String quoteId) {
    final index = _quotations.indexWhere((q) => q.id == quoteId);
    if (index != -1) {
      _quotations[index].status = 'Closed';

      final campIndex = _campaigns.indexWhere((c) => c.quotationId == quoteId);
      if (campIndex != -1) {
        _campaigns[campIndex].status = 'Deal Won';
      }

      notifyListeners();
    }
  }

  String buildClientSanitizationContext(Client client, Map<String, bool> selectedFields) {
    List<String> parts = [];
    if (selectedFields['gst'] == true && client.gst != null && client.gst!.isNotEmpty) {
      parts.add('GST Number: ${client.gst}');
    }
    if (selectedFields['pan'] == true && client.pan != null && client.pan!.isNotEmpty) {
      parts.add('PAN: ${client.pan}');
    }
    if (selectedFields['clientScale'] == true && client.clientScale != null && client.clientScale!.isNotEmpty) {
      parts.add('Client Scale: ${client.clientScale}');
    }
    if (selectedFields['priority'] == true && client.priority != null && client.priority!.isNotEmpty) {
      parts.add('Priority Classification: ${client.priority}');
    }
    if (selectedFields['industry'] == true && client.industry != null && client.industry!.isNotEmpty) {
      parts.add('Business Industry: ${client.industry}');
    }
    if (selectedFields['yearsInBusiness'] == true && client.yearsInBusiness != null) {
      parts.add('Years in Business: ${client.yearsInBusiness}');
    }
    for (var entry in client.customFields.entries) {
      if (selectedFields[entry.key] == true && entry.value.isNotEmpty) {
        parts.add('${entry.key}: ${entry.value}');
      }
    }
    if (parts.isEmpty) return '';
    return '\n\n[Client Business Context - Use this to personalize the message]\n${parts.join('\n')}';
  }

  Future<String> generateAIContent(String promptInput, {Client? client, Map<String, bool>? sanitizationFields}) async {
    try {
      List<String> history = await getMessageHistory();
      List<String> tonePrompts = await getTonePrompts();

      String toneInstruction = '';
      if (history.isNotEmpty || tonePrompts.isNotEmpty) {
        toneInstruction = '\n\n[TONE MATCHING INSTRUCTION]\n'
            'Analyze the following past messages and prompts from this salesperson. '
            'You MUST match their writing style, tone, formality level, vocabulary patterns, '
            'greeting style, and sentence structure. Mirror their personality in your response.\n';
      }

      String historyContext = history.isNotEmpty
          ? '\n[Past Messages - Analyze these for tone & style]\n${history.join("\n---\n")}'
          : '';
      String tonePromptsContext = tonePrompts.isNotEmpty
          ? '\n[Past Prompts - Analyze these for intent & style]\n${tonePrompts.join("\n---\n")}'
          : '';

      String sanitizationContext = '';
      if (client != null && sanitizationFields != null) {
        sanitizationContext = buildClientSanitizationContext(client, sanitizationFields);
      }

      String finalPrompt = promptInput + sanitizationContext + toneInstruction + historyContext + tonePromptsContext;

      await saveTonePrompt(promptInput);

      final response = await http.post(
        Uri.parse('${AppConfig.geminiUrl}?key=${AppConfig.geminiApiKey}'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          "contents": [
            {
              "parts": [
                {"text": finalPrompt},
              ],
            },
          ],
        }),
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data['candidates'] != null && data['candidates'].isNotEmpty) {
          return data['candidates'][0]['content']['parts'][0]['text'];
        }
        return "AI generated no text.";
      } else {
        return "Error ${response.statusCode}: Check console.";
      }
    } catch (e) {
      return "Network Error: Unable to reach AI.";
    }
  }

  Future<String> getAnalyticsInsights() async {
    double realizedRev = _quotations
        .where((q) => q.status == 'Closed')
        .fold(0, (sum, q) => sum + q.totalAmount);
    double pipelineRev = _quotations
        .where((q) => q.status != 'Closed')
        .fold(0, (sum, q) => sum + q.totalAmount);
    int total = _quotations.length;
    int closed = _quotations.where((q) => q.status == 'Closed').length;

    String prompt =
        "Act as a Sales Analytics Expert. Analyze this data: "
        "Total Quotes: $total, Closed Deals: $closed, Realized Revenue: ₹$realizedRev, Pipeline Value: ₹$pipelineRev. "
        "Provide 2 short, specific actionable insights for the sales team to improve conversion. "
        "Do not use markdown formatting.";

    return await generateAIContent(prompt);
  }

  void createQuotation(
    Quotation quote,
    Map<CampaignChannel, DateTime> schedule,
  ) async {
    _quotations.add(quote);

    String fullMessage =
        "Hello ${quote.client.name},\n\n${quote.aiGeneratedNote}\n\n"
        "Total: ₹${quote.totalAmount.toStringAsFixed(2)}\n\n"
        "Sent via Smart Quote AI.\nSender Contact: ${AppConfig.senderWhatsApp}";

    final emailCmpId = "CMP-${Random().nextInt(9999)}";
    final whatsappCmpId = "CMP-${Random().nextInt(9999)}";
    final smsCmpId = "CMP-${Random().nextInt(9999)}";

    _campaigns.add(
      Campaign(
        id: emailCmpId,
        quotationId: quote.id,
        clientName: quote.client.name,
        clientPhone: quote.client.phone,
        channel: CampaignChannel.email,
        message: "Quote PDF via Email",
        scheduledAt: schedule[CampaignChannel.email]!,
        quotationRef: quote,
      ),
    );

    _campaigns.add(
      Campaign(
        id: whatsappCmpId,
        quotationId: quote.id,
        clientName: quote.client.name,
        clientPhone: quote.client.phone,
        channel: CampaignChannel.whatsapp,
        message: fullMessage,
        scheduledAt: schedule[CampaignChannel.whatsapp]!,
        quotationRef: quote,
      ),
    );

    _campaigns.add(
      Campaign(
        id: smsCmpId,
        quotationId: quote.id,
        clientName: quote.client.name,
        clientPhone: quote.client.phone,
        channel: CampaignChannel.sms,
        message: fullMessage,
        scheduledAt: schedule[CampaignChannel.sms]!,
        quotationRef: quote,
      ),
    );

    _campaigns.sort((a, b) => a.scheduledAt.compareTo(b.scheduledAt));
    
    // Save AI generated message to history, scheduling will happen via Timer
    saveMessageToHistory(fullMessage);
    notifyListeners();
  }

  void _updateCampaignStatus(String campaignId, String status) {
    final idx = _campaigns.indexWhere((c) => c.id == campaignId);
    if (idx != -1) {
      _campaigns[idx].status = status;
    }
  }

  Future<bool> _sendAutomaticEmail(
    String recipient,
    String subject,
    String textBody, {
    Uint8List? pdfAttachment,
    String? attachmentName,
  }) async {
    String username = currentUser?.emailConfig ?? 'arpitdxt48@gmail.com';
    String password = currentUser?.googleAppPass ?? 'ingclkyrommrlbgo';

    final smtpServer = gmail(username, password);
    final message = Message()
      ..from = Address(username, 'Smart Quote AI')
      ..recipients.add(recipient)
      ..subject = subject
      ..text = textBody;
      
    if (pdfAttachment != null && attachmentName != null) {
      message.attachments = [
        StreamAttachment(Stream.fromIterable([pdfAttachment.toList()]), 'application/pdf', fileName: attachmentName)
      ];
    }

    try {
      await send(message, smtpServer);
      print('Email sent successfully to $recipient');
      return true;
    } on MailerException catch (e) {
      print('Email failed: ${e.toString()}');
      return false;
    } catch (e) {
      print('Email error: $e');
      return false;
    }
  }

  Future<bool> _sendTwilioSMS(String toPhone, String body) async {
    final sid = currentUser?.twilioSid;
    final auth = currentUser?.twilioAuth;
    final from = currentUser?.twilioPhone;
    if (sid == null || auth == null || from == null || sid.isEmpty) {
      print('Twilio SMS: Not configured, skipping. Configure in Profile.');
      return false;
    }
    try {
      final url = Uri.parse('https://api.twilio.com/2010-04-01/Accounts/$sid/Messages.json');
      final response = await http.post(
        url,
        headers: {'Authorization': 'Basic ${base64Encode(utf8.encode('$sid:$auth'))}'},
        body: {'From': from, 'To': toPhone, 'Body': body},
      );
      if (response.statusCode == 201) {
        print('Twilio SMS sent to $toPhone');
        return true;
      } else {
        print('Twilio SMS failed: ${response.statusCode} ${response.body}');
        return false;
      }
    } catch (e) {
      print('Twilio SMS error: $e');
      return false;
    }
  }

  Future<bool> _sendTwilioWhatsApp(String toPhone, String body) async {
    final sid = currentUser?.twilioSid;
    final auth = currentUser?.twilioAuth;
    final from = currentUser?.twilioPhone;
    if (sid == null || auth == null || from == null || sid.isEmpty) {
      print('Twilio WhatsApp: Not configured, skipping. Configure in Profile.');
      return false;
    }
    try {
      final url = Uri.parse('https://api.twilio.com/2010-04-01/Accounts/$sid/Messages.json');
      final response = await http.post(
        url,
        headers: {'Authorization': 'Basic ${base64Encode(utf8.encode('$sid:$auth'))}'},
        body: {'From': 'whatsapp:$from', 'To': 'whatsapp:$toPhone', 'Body': body},
      );
      if (response.statusCode == 201) {
        print('Twilio WhatsApp sent to $toPhone');
        return true;
      } else {
        print('Twilio WhatsApp failed: ${response.statusCode} ${response.body}');
        return false;
      }
    } catch (e) {
      print('Twilio WhatsApp error: $e');
      return false;
    }
  }

  String? _encodeQueryParameters(Map<String, String> params) {
    return params.entries
        .map(
          (e) =>
              '${Uri.encodeComponent(e.key)}=${Uri.encodeComponent(e.value)}',
        )
        .join('&');
  }

  Future<Uint8List> generatePdf(Quotation quote) async {
    final pdf = pw.Document();
    pdf.addPage(
      pw.Page(
        build: (pw.Context context) {
          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Header(
                level: 0,
                child: pw.Text(
                  "SMART QUOTE AI",
                  style: pw.TextStyle(
                    fontSize: 24,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
              ),
              pw.Text("Sender Contact: ${AppConfig.senderWhatsApp}"),
              pw.SizedBox(height: 20),
              pw.Text("Quote ID: ${quote.id}"),
              pw.Text("Date: ${DateFormat('yyyy-MM-dd').format(quote.date)}"),
              pw.Divider(),
              pw.Text("To: ${quote.client.name}"),
              pw.Text("Phone: ${quote.client.phone}"),
              pw.SizedBox(height: 20),
              pw.Text(
                "Message:",
                style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
              ),
              pw.Text(
                quote.aiGeneratedNote,
                style: pw.TextStyle(fontStyle: pw.FontStyle.italic),
              ),
              pw.SizedBox(height: 20),
              pw.Table.fromTextArray(
                headers: ['Product', 'Qty', 'Unit Price', 'Disc %', 'Total'],
                data: quote.items
                    .map(
                      (item) => [
                        item.product.name,
                        item.quantity,
                        item.unitPrice.toStringAsFixed(2),
                        item.discountPercent.toString(),
                        item.total.toStringAsFixed(2),
                      ],
                    )
                    .toList(),
              ),
              pw.SizedBox(height: 20),
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.end,
                children: [
                  pw.Text(
                    "Total: ${quote.totalAmount.toStringAsFixed(2)}",
                    style: pw.TextStyle(
                      fontSize: 18,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
    return pdf.save();
  }
}

class UserManagementScreen extends StatefulWidget {
  final UserRole roleToManage;
  final String title;
  const UserManagementScreen({super.key, required this.roleToManage, required this.title});
  @override
  State<UserManagementScreen> createState() => _UserManagementScreenState();
}

class _UserManagementScreenState extends State<UserManagementScreen> {
  final _usernameCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  bool _isLoading = false;
  List<User> _users = [];

  @override
  void initState() {
    super.initState();
    _loadUsers();
  }

  void _loadUsers() async {
    final provider = Provider.of<AppDataProvider>(context, listen: false);
    final users = await provider.getUsersByRole(widget.roleToManage);
    if (mounted) setState(() => _users = users);
  }

  @override
  Widget build(BuildContext context) {
    final provider = Provider.of<AppDataProvider>(context, listen: false);
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  Text("Create New ${widget.roleToManage == UserRole.manager ? 'Manager' : 'Employee'}", style: const TextStyle(fontWeight: FontWeight.bold)),
                  TextField(controller: _usernameCtrl, decoration: const InputDecoration(labelText: "Username")),
                  TextField(controller: _passwordCtrl, decoration: const InputDecoration(labelText: "Password")),
                  const SizedBox(height: 10),
                  _isLoading ? const CircularProgressIndicator() : ElevatedButton(
                    onPressed: () async {
                      if (_usernameCtrl.text.isEmpty || _passwordCtrl.text.isEmpty) return;
                      setState(() => _isLoading = true);
                      String? error = await provider.createUser(_usernameCtrl.text, _passwordCtrl.text, widget.roleToManage);
                      if (mounted) setState(() => _isLoading = false);
                      if (error == null) {
                        _usernameCtrl.clear();
                        _passwordCtrl.clear();
                        _loadUsers();
                        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("User Created")));
                      } else {
                        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("Error: \$error"), duration: const Duration(seconds: 5)));
                      }
                    },
                    child: const Text("Create User"),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),
          const Text("Existing Users", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
          ..._users.map((u) => Card(
            child: ListTile(
              leading: const Icon(Icons.person),
              title: Text(u.username),
              subtitle: Text("Role: ${u.role.name} | Max Disc: ${u.maxDiscountLimit.toStringAsFixed(0)}%"),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (provider.currentUser?.role == UserRole.manager || provider.currentUser?.role == UserRole.admin)
                    IconButton(
                      icon: const Icon(Icons.percent, color: Colors.blue),
                      tooltip: "Set Discount Limit",
                      onPressed: () {
                        final ctrl = TextEditingController(text: u.maxDiscountLimit.toStringAsFixed(0));
                        showDialog(
                          context: context,
                          builder: (ctx) => AlertDialog(
                            title: Text("Discount Limit for ${u.username}"),
                            content: TextField(
                              controller: ctrl,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(labelText: "Max Discount % without approval", border: OutlineInputBorder()),
                            ),
                            actions: [
                              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text("Cancel")),
                              ElevatedButton(
                                onPressed: () async {
                                  await provider.setDiscountLimit(u.username, double.tryParse(ctrl.text) ?? 15.0);
                                  _loadUsers();
                                  if (mounted) Navigator.pop(ctx);
                                  if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Discount limit updated")));
                                },
                                child: const Text("Save"),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  if (provider.currentUser?.role == UserRole.admin || provider.currentUser?.role == UserRole.manager)
                    IconButton(
                      icon: const Icon(Icons.delete, color: Colors.red),
                      onPressed: () async {
                        await provider.deleteUser(u.username);
                        _loadUsers();
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("User Deleted")));
                        }
                      },
                    ),
                ],
              ),
            ),
          )),
        ],
      ),
    );
  }
}

class NavigationItem {
  final Widget screen;
  final IconData icon;
  final String label;
  NavigationItem(this.screen, this.icon, this.label);
}

class MainNavigationShell extends StatefulWidget {
  const MainNavigationShell({super.key});
  @override
  State<MainNavigationShell> createState() => _MainNavigationShellState();
}

class _MainNavigationShellState extends State<MainNavigationShell> {
  int _selectedIndex = 0;

  List<NavigationItem> _getItems(UserRole? role) {
    List<NavigationItem> items = [];

    if (role == UserRole.admin) {
      items.add(NavigationItem(const UserManagementScreen(roleToManage: UserRole.manager, title: 'Managers'), Icons.admin_panel_settings, 'Managers'));
      items.add(NavigationItem(const ManagerMessagesScreen(type: 'review'), Icons.rate_review, 'Reviews'));
      items.add(NavigationItem(const ManagerMessagesScreen(type: 'message'), Icons.message, 'Messages'));
      items.add(NavigationItem(const AnalyticsScreen(), Icons.analytics, 'Stats'));
    } else if (role == UserRole.manager || role == UserRole.botManager) {
      items.add(NavigationItem(const DashboardScreen(), Icons.dashboard, 'Dashboard'));
      items.add(NavigationItem(const CampaignsScreen(), Icons.campaign, 'Campaigns'));
      items.add(NavigationItem(const ManageDataScreen(), Icons.data_usage, 'Data'));
      items.add(NavigationItem(const ManageClientScreen(), Icons.business, 'Clients'));
      items.add(NavigationItem(const UserManagementScreen(roleToManage: UserRole.employee, title: 'Employees'), Icons.people, 'Employees'));
      items.add(NavigationItem(const SendManagerMessageScreen(), Icons.send, 'Send Msg'));
      items.add(NavigationItem(const DiscountApprovalsScreen(), Icons.percent, 'Discounts'));
      items.add(NavigationItem(const AnalyticsScreen(), Icons.analytics, 'Stats'));
    } else if (role == UserRole.devTeam) {
      items.add(NavigationItem(const DevTeamDashboardScreen(), Icons.developer_board, 'Requests'));
      items.add(NavigationItem(const AnalyticsScreen(), Icons.analytics, 'Stats'));
    } else {
      items.add(NavigationItem(const DashboardScreen(), Icons.dashboard, 'Dashboard'));
      items.add(NavigationItem(const CampaignsScreen(), Icons.campaign, 'Campaigns'));
      items.add(NavigationItem(const ManageDataScreen(), Icons.data_usage, 'Data'));
      items.add(NavigationItem(const ManageClientScreen(), Icons.business, 'Clients'));
      items.add(NavigationItem(const EmployeeMessagesScreen(), Icons.message, 'Msgs'));
      items.add(NavigationItem(const AnalyticsScreen(), Icons.analytics, 'Stats'));
    }
    return items;
  }

  @override
  Widget build(BuildContext context) {
    final user = Provider.of<AppDataProvider>(context).currentUser;
    final items = _getItems(user?.role);
    if (_selectedIndex >= items.length) _selectedIndex = 0;

    return Scaffold(
      body: Row(
        children: [
          if (MediaQuery.of(context).size.width > 600)
            NavigationRail(
              selectedIndex: _selectedIndex,
              onDestinationSelected: (int index) =>
                  setState(() => _selectedIndex = index),
              labelType: NavigationRailLabelType.all,
              destinations: items.map((i) => NavigationRailDestination(
                icon: Icon(i.icon),
                label: Text(i.label),
              )).toList(),
            ),
          Expanded(child: items[_selectedIndex].screen),
        ],
      ),
      bottomNavigationBar: MediaQuery.of(context).size.width <= 600
          ? BottomNavigationBar(
              currentIndex: _selectedIndex,
              onTap: (index) => setState(() => _selectedIndex = index),
              type: BottomNavigationBarType.fixed,
              selectedItemColor: Colors.indigo,
              unselectedItemColor: Colors.grey,
              items: items.map((i) => BottomNavigationBarItem(
                icon: Icon(i.icon),
                label: i.label,
              )).toList(),
            )
          : null,
      floatingActionButton: (_selectedIndex == 0 && user?.role != UserRole.admin)
          ? FloatingActionButton.extended(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const CreateQuoteScreen()),
              ),
              label: const Text("New Quote"),
              icon: const Icon(Icons.add_task),
            )
          : null,
    );
  }
}

class DashboardScreen extends StatelessWidget {
  const DashboardScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final data = Provider.of<AppDataProvider>(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text("Dashboard"),
        actions: [
          IconButton(
            icon: const Icon(Icons.person),
            tooltip: "Profile & Mail Config",
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const UserProfileScreen()),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.logout),
            onPressed: () =>
                Provider.of<AppDataProvider>(context, listen: false).logout(),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _MetricCard(
            title: "Total Quotes",
            value: "${data.quotations.length}",
            icon: Icons.description,
            color: Colors.blue,
          ),
          const SizedBox(height: 12),
          _MetricCard(
            title: "Pending Actions",
            value:
                "${data.campaigns.where((c) => c.status == 'Scheduled').length}",
            icon: Icons.pending_actions,
            color: Colors.orange,
          ),
          const SizedBox(height: 24),
          const Text(
            "Recent Quotations",
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          data.quotations.isEmpty
              ? const Center(
                  child: Padding(
                    padding: EdgeInsets.all(40),
                    child: Text(
                      "No quotes yet.",
                      style: TextStyle(color: Colors.grey),
                    ),
                  ),
                )
              : ListView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: data.quotations.length,
                  itemBuilder: (context, index) {
                    final quote = data.quotations[index];
                    return Card(
                      child: ListTile(
                        leading: CircleAvatar(
                          backgroundColor: Colors.indigo.shade50,
                          child: Text(quote.client.name[0]),
                        ),
                        title: Text(quote.client.name),
                        subtitle: Text(
                          "₹${quote.totalAmount.toStringAsFixed(2)} • ${quote.status}",
                        ),
                        trailing: IconButton(
                          icon: const Icon(Icons.picture_as_pdf),
                          onPressed: () async {
                            final pdfData = await data.generatePdf(quote);
                            await Printing.layoutPdf(
                              onLayout: (format) => pdfData,
                            );
                          },
                        ),
                      ),
                    );
                  },
                ),
        ],
      ),
    );
  }
}

class _MetricCard extends StatelessWidget {
  final String title;
  final String value;
  final IconData icon;
  final Color color;
  const _MetricCard({
    required this.title,
    required this.value,
    required this.icon,
    required this.color,
  });
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [BoxShadow(color: Colors.black12, blurRadius: 4)],
      ),
      child: Row(
        children: [
          Icon(icon, color: color, size: 30),
          const SizedBox(width: 20),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                value,
                style: const TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                ),
              ),
              Text(title, style: TextStyle(color: Colors.grey.shade600)),
            ],
          ),
        ],
      ),
    );
  }
}

class AnalyticsScreen extends StatelessWidget {
  const AnalyticsScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final data = Provider.of<AppDataProvider>(context);
    double realizedRev = data.quotations
        .where((q) => q.status == 'Closed')
        .fold(0, (sum, q) => sum + q.totalAmount);
    double pipelineRev = data.quotations
        .where((q) => q.status != 'Closed')
        .fold(0, (sum, q) => sum + q.totalAmount);

    return Scaffold(
      appBar: AppBar(title: const Text("Analytics & AI Insights")),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            "Financial Performance",
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _statBox(
                  "Realized Revenue",
                  "₹${realizedRev.toStringAsFixed(0)}",
                  Colors.green,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _statBox(
                  "Pipeline Value",
                  "₹${pipelineRev.toStringAsFixed(0)}",
                  Colors.orange,
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          const Text(
            "Gemini AI Analysis",
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
          ),
          const SizedBox(height: 10),
          FutureBuilder<String>(
            future: data.getAnalyticsInsights(),
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const LinearProgressIndicator();
              }
              if (snapshot.hasError) {
                return const Text("Could not fetch insights.");
              }
              return Card(
                color: Colors.indigo.shade50,
                child: Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Row(
                        children: [
                          Icon(Icons.auto_awesome, color: Colors.indigo),
                          SizedBox(width: 8),
                          Text(
                            "Live Strategic Advice",
                            style: TextStyle(fontWeight: FontWeight.bold),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Text(
                        snapshot.data ?? "No data available.",
                        style: const TextStyle(fontSize: 16),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _statBox(String label, String value, Color color) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withOpacity(0.3)),
      ),
      child: Column(
        children: [
          Text(
            value,
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
          Text(label),
        ],
      ),
    );
  }
}

class ManageDataScreen extends StatefulWidget {
  const ManageDataScreen({super.key});
  @override
  State<ManageDataScreen> createState() => _ManageDataScreenState();
}

class _ManageDataScreenState extends State<ManageDataScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final Map<String, TextEditingController> _clientControllers = {};
  final Map<String, TextEditingController> _productControllers = {};
  Map<String, bool> _aiFields = {};
  bool _controllersInitialized = false;

  @override
  void initState() {
    _tabController = TabController(length: 2, vsync: this);
    super.initState();
  }

  void _initControllers(AppDataProvider provider) {
    if (_controllersInitialized) return;
    _controllersInitialized = true;
    for (var def in provider.clientFieldDefs) {
      _clientControllers[def.key] = TextEditingController();
      _clientControllers[def.key]!.addListener(() { if (mounted) setState(() {}); });
      _aiFields[def.key] = !(def.key == 'gst' || def.key == 'pan' || def.key == 'name' || def.key == 'email' || def.key == 'phone');
    }
    for (var def in provider.productFieldDefs) {
      _productControllers[def.key] = TextEditingController();
    }
  }

  void _ensureControllers(List<CustomFieldDefinition> defs, Map<String, TextEditingController> ctrls, {bool isClient = false}) {
    for (var def in defs) {
      if (!ctrls.containsKey(def.key)) {
        ctrls[def.key] = TextEditingController();
        if (isClient) {
          ctrls[def.key]!.addListener(() { if (mounted) setState(() {}); });
          _aiFields[def.key] = !(def.key == 'gst' || def.key == 'pan' || def.key == 'name' || def.key == 'email' || def.key == 'phone');
        }
      }
    }
  }

  @override
  void dispose() {
    for (var c in _clientControllers.values) c.dispose();
    for (var c in _productControllers.values) c.dispose();
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final provider = Provider.of<AppDataProvider>(context);
    _initControllers(provider);
    _ensureControllers(provider.clientFieldDefs, _clientControllers, isClient: true);
    _ensureControllers(provider.productFieldDefs, _productControllers);

    return Scaffold(
      appBar: AppBar(
        title: const Text("Manage Data"),
        bottom: TabBar(controller: _tabController, tabs: const [Tab(text: "Clients"), Tab(text: "Products")]),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [_buildClientTab(provider), _buildProductTab(provider)],
      ),
    );
  }

  Widget _buildClientTab(AppDataProvider provider) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Align(
          alignment: Alignment.centerRight,
          child: TextButton.icon(
            icon: const Icon(Icons.settings, size: 18),
            label: const Text("Manage Client Fields"),
            onPressed: () => _showManageFieldsSheet(context, provider, isClient: true),
          ),
        ),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              children: [
                const Text("Add New Client", style: TextStyle(fontWeight: FontWeight.bold)),
                ...provider.clientFieldDefs.map((def) => _buildDynamicField(def, _clientControllers)),
                const SizedBox(height: 16),
                _buildSanitizationSection(provider),
                const SizedBox(height: 10),
                ElevatedButton(onPressed: () => _addClient(provider), child: const Text("Add Client")),
              ],
            ),
          ),
        ),
        ...provider.clients.map(
          (c) => ListTile(
            title: Text(c.name),
            subtitle: Text(c.email),
            trailing: IconButton(
              icon: const Icon(Icons.delete, color: Colors.red),
              onPressed: () {
                provider.removeClient(c.id);
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Client Deleted")));
              },
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildProductTab(AppDataProvider provider) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Align(
          alignment: Alignment.centerRight,
          child: TextButton.icon(
            icon: const Icon(Icons.settings, size: 18),
            label: const Text("Manage Product Fields"),
            onPressed: () => _showManageFieldsSheet(context, provider, isClient: false),
          ),
        ),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              children: [
                const Text("Add New Product", style: TextStyle(fontWeight: FontWeight.bold)),
                ...provider.productFieldDefs.map((def) => _buildDynamicField(def, _productControllers)),
                const SizedBox(height: 10),
                ElevatedButton(onPressed: () => _addProduct(provider), child: const Text("Add Product")),
              ],
            ),
          ),
        ),
        ...provider.products.map(
          (p) => ListTile(
            title: Text(p.name),
            subtitle: Text("₹${p.basePrice}"),
            trailing: IconButton(
              icon: const Icon(Icons.delete, color: Colors.red),
              onPressed: () {
                provider.removeProduct(p.id);
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Product Deleted")));
              },
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildDynamicField(CustomFieldDefinition def, Map<String, TextEditingController> ctrls) {
    final ctrl = ctrls[def.key];
    if (ctrl == null) return const SizedBox.shrink();
    return TextField(
      controller: ctrl,
      keyboardType: def.fieldType == 'number' ? TextInputType.number : TextInputType.text,
      decoration: InputDecoration(labelText: "${def.label}${def.required ? '' : ' (Optional)'}"),
    );
  }

  Widget _buildSanitizationSection(AppDataProvider provider) {
    final sanitizable = provider.clientFieldDefs.where((f) => f.key != 'name' && f.key != 'email' && f.key != 'phone').toList();
    return Card(
      color: Colors.teal.shade50,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Icon(Icons.tune, color: Colors.teal.shade700),
              const SizedBox(width: 8),
              const Text("Data Enrichment for AI", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
            ]),
            const SizedBox(height: 4),
            const Text("Select which client data to share with AI for better personalization:", style: TextStyle(color: Colors.grey, fontSize: 12)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 4,
              runSpacing: 4,
              children: sanitizable.map((def) {
                final value = _clientControllers[def.key]?.text ?? '';
                return _buildAIChip(def.label, def.key, value);
              }).toList(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAIChip(String label, String key, String value) {
    final hasValue = value.isNotEmpty;
    return FilterChip(
      label: Text(hasValue ? "$label: $value" : "$label: N/A", style: TextStyle(fontSize: 11, color: hasValue ? null : Colors.grey)),
      selected: _aiFields[key] == true && hasValue,
      onSelected: hasValue ? (val) => setState(() => _aiFields[key] = val) : null,
      selectedColor: Colors.teal.shade200,
      checkmarkColor: Colors.white,
      disabledColor: Colors.grey.shade200,
    );
  }

  void _addClient(AppDataProvider provider) {
    final name = _clientControllers['name']?.text ?? '';
    final email = _clientControllers['email']?.text ?? '';
    final phone = _clientControllers['phone']?.text ?? '';
    if (name.isEmpty) { ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Client name is required"))); return; }

    Map<String, String> customFields = {};
    for (var def in provider.clientFieldDefs) {
      if (!def.isDefault) {
        final val = _clientControllers[def.key]?.text ?? '';
        if (val.isNotEmpty) customFields[def.key] = val;
      }
    }

    provider.addClient(Client(
      id: DateTime.now().toString(), name: name, type: ClientType.sme, region: "Unknown", email: email, phone: phone,
      gst: _clientControllers['gst']?.text.isEmpty ?? true ? null : _clientControllers['gst']!.text,
      pan: _clientControllers['pan']?.text.isEmpty ?? true ? null : _clientControllers['pan']!.text,
      clientScale: _clientControllers['clientScale']?.text.isEmpty ?? true ? null : _clientControllers['clientScale']!.text,
      priority: _clientControllers['priority']?.text.isEmpty ?? true ? null : _clientControllers['priority']!.text,
      industry: _clientControllers['industry']?.text.isEmpty ?? true ? null : _clientControllers['industry']!.text,
      yearsInBusiness: int.tryParse(_clientControllers['yearsInBusiness']?.text ?? ''),
      aiFields: Map<String, bool>.from(_aiFields),
      customFields: customFields,
    ));
    for (var c in _clientControllers.values) c.clear();
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Client Added")));
  }

  void _addProduct(AppDataProvider provider) {
    final name = _productControllers['name']?.text ?? '';
    if (name.isEmpty) { ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Product name is required"))); return; }

    Map<String, String> customFields = {};
    for (var def in provider.productFieldDefs) {
      if (!def.isDefault) {
        final val = _productControllers[def.key]?.text ?? '';
        if (val.isNotEmpty) customFields[def.key] = val;
      }
    }

    provider.addProduct(Product(
      id: DateTime.now().toString(), name: name,
      description: _productControllers['description']?.text.isEmpty ?? true ? null : _productControllers['description']!.text,
      category: _productControllers['category']?.text.isEmpty ?? true ? null : _productControllers['category']!.text,
      basePrice: double.tryParse(_productControllers['basePrice']?.text ?? '') ?? 0,
      gstRate: double.tryParse(_productControllers['gstRate']?.text ?? '') ?? 18.0,
      otherTaxesRate: double.tryParse(_productControllers['otherTaxesRate']?.text ?? '') ?? 0.0,
      chargesRate: double.tryParse(_productControllers['chargesRate']?.text ?? '') ?? 0.0,
      customFields: customFields,
    ));
    for (var c in _productControllers.values) c.clear();
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Product Added")));
  }

  void _showManageFieldsSheet(BuildContext context, AppDataProvider provider, {required bool isClient}) {
    final defs = isClient ? List<CustomFieldDefinition>.from(provider.clientFieldDefs) : List<CustomFieldDefinition>.from(provider.productFieldDefs);
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => _ManageFieldsSheet(
        defs: defs, isClient: isClient,
        onSave: (updated) {
          if (isClient) {
            final curKeys = updated.map((d) => d.key).toSet();
            for (var key in provider.clientFieldDefs.map((d) => d.key).toSet().difference(curKeys)) provider.removeClientFieldDef(key);
            for (var def in updated) {
              if (provider.clientFieldDefs.any((d) => d.key == def.key)) {
                provider.updateClientFieldDef(def.key, label: def.label, fType: def.fieldType, req: def.required);
              } else { provider.addClientFieldDef(def); }
            }
          } else {
            final curKeys = updated.map((d) => d.key).toSet();
            for (var key in provider.productFieldDefs.map((d) => d.key).toSet().difference(curKeys)) provider.removeProductFieldDef(key);
            for (var def in updated) {
              if (provider.productFieldDefs.any((d) => d.key == def.key)) {
                provider.updateProductFieldDef(def.key, label: def.label, fType: def.fieldType, req: def.required);
              } else { provider.addProductFieldDef(def); }
            }
          }
          setState(() { _controllersInitialized = false; });
        },
      ),
    );
  }
}

class _ManageFieldsSheet extends StatefulWidget {
  final List<CustomFieldDefinition> defs;
  final bool isClient;
  final Function(List<CustomFieldDefinition>) onSave;
  const _ManageFieldsSheet({required this.defs, required this.isClient, required this.onSave});
  @override
  State<_ManageFieldsSheet> createState() => _ManageFieldsSheetState();
}

class _ManageFieldsSheetState extends State<_ManageFieldsSheet> {
  late List<CustomFieldDefinition> _defs;
  final _newKeyCtrl = TextEditingController();
  final _newLabelCtrl = TextEditingController();
  String _newFieldType = 'text';

  @override
  void initState() { super.initState(); _defs = List.from(widget.defs); }

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      initialChildSize: 0.7, maxChildSize: 0.9, minChildSize: 0.4, expand: false,
      builder: (context, scrollCtrl) => Padding(
        padding: const EdgeInsets.all(16),
        child: ListView(
          controller: scrollCtrl,
          children: [
            Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              Text("Manage ${widget.isClient ? 'Client' : 'Product'} Fields", style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
              ElevatedButton(onPressed: () { widget.onSave(_defs); Navigator.pop(context); }, child: const Text("Save")),
            ]),
            const Divider(),
            const Text("Current Fields:", style: TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            ..._defs.asMap().entries.map((entry) {
              final def = entry.value;
              return Card(
                child: ListTile(
                  leading: Icon(def.isDefault ? Icons.lock_outline : Icons.drag_handle, color: def.isDefault ? Colors.grey : Colors.indigo, size: 20),
                  title: Text(def.label),
                  subtitle: Text("Key: ${def.key} | Type: ${def.fieldType}${def.required ? ' | Required' : ''}"),
                  trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                    IconButton(icon: const Icon(Icons.edit, size: 18), onPressed: () {
                      final ctrl = TextEditingController(text: def.label);
                      showDialog(context: context, builder: (ctx) => AlertDialog(
                        title: const Text("Edit Field Label"),
                        content: TextField(controller: ctrl, decoration: const InputDecoration(labelText: "Label", border: OutlineInputBorder())),
                        actions: [
                          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text("Cancel")),
                          ElevatedButton(onPressed: () { setState(() => def.label = ctrl.text); Navigator.pop(ctx); }, child: const Text("Save")),
                        ],
                      ));
                    }),
                    if (!def.isDefault) IconButton(icon: const Icon(Icons.delete, color: Colors.red, size: 18), onPressed: () => setState(() => _defs.removeAt(entry.key))),
                  ]),
                ),
              );
            }),
            const Divider(),
            const Text("Add New Field:", style: TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            TextField(controller: _newKeyCtrl, decoration: const InputDecoration(labelText: "Field Key (no spaces)", border: OutlineInputBorder(), isDense: true)),
            const SizedBox(height: 8),
            TextField(controller: _newLabelCtrl, decoration: const InputDecoration(labelText: "Display Label", border: OutlineInputBorder(), isDense: true)),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              value: _newFieldType,
              decoration: const InputDecoration(labelText: "Field Type", border: OutlineInputBorder(), isDense: true),
              items: const [DropdownMenuItem(value: 'text', child: Text("Text")), DropdownMenuItem(value: 'number', child: Text("Number"))],
              onChanged: (v) => setState(() => _newFieldType = v!),
            ),
            const SizedBox(height: 8),
            ElevatedButton.icon(
              icon: const Icon(Icons.add),
              label: const Text("Add Field"),
              onPressed: () {
                if (_newKeyCtrl.text.isEmpty || _newLabelCtrl.text.isEmpty) return;
                final key = _newKeyCtrl.text.replaceAll(' ', '_').toLowerCase();
                if (_defs.any((d) => d.key == key)) { ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Key already exists!"))); return; }
                setState(() { _defs.add(CustomFieldDefinition(key: key, label: _newLabelCtrl.text, fieldType: _newFieldType, isDefault: false)); });
                _newKeyCtrl.clear(); _newLabelCtrl.clear();
              },
            ),
          ],
        ),
      ),
    );
  }
}

class CampaignsScreen extends StatefulWidget {
  const CampaignsScreen({super.key});
  @override
  State<CampaignsScreen> createState() => _CampaignsScreenState();
}

class _CampaignsScreenState extends State<CampaignsScreen> {
  String? _selectedClient;

  @override
  Widget build(BuildContext context) {
    var campaigns = Provider.of<AppDataProvider>(context).campaigns;
    final clients = campaigns.map((c) => c.clientName).toSet().toList();
    
    if (_selectedClient != null && _selectedClient!.isNotEmpty) {
      campaigns = campaigns.where((c) => c.clientName == _selectedClient).toList();
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text("Campaign Orchestration"),
        actions: [
          if (clients.isNotEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16.0),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<String>(
                  value: _selectedClient == '' || !clients.contains(_selectedClient) ? null : _selectedClient,
                  hint: const Text("All Clients", style: TextStyle(color: Colors.white)),
                  dropdownColor: Colors.blueGrey,
                  iconEnabledColor: Colors.white,
                  style: const TextStyle(color: Colors.white),
                  items: [
                    const DropdownMenuItem<String>(value: null, child: Text("All Clients")),
                    ...clients.map((c) => DropdownMenuItem<String>(value: c, child: Text(c))),
                  ],
                  onChanged: (val) {
                    setState(() {
                      _selectedClient = val;
                    });
                  },
                ),
              ),
            ),
        ],
      ),
      body: campaigns.isEmpty
          ? const Center(child: Text("No active campaigns."))
          : ListView.builder(
              itemCount: campaigns.length,
              itemBuilder: (context, index) {
                final camp = campaigns[index];
                IconData icon = camp.channel == CampaignChannel.email
                    ? Icons.email
                    : camp.channel == CampaignChannel.whatsapp
                    ? Icons.chat
                    : Icons.sms;
                Color color = camp.channel == CampaignChannel.email
                    ? Colors.blue
                    : camp.channel == CampaignChannel.whatsapp
                    ? Colors.green
                    : Colors.orange;

                return Card(
                  child: ExpansionTile(
                    leading: Icon(icon, color: color),
                    title: Text(
                      "${camp.channel.name.toUpperCase()} - ${camp.clientName}",
                    ),
                    subtitle: Text(
                      "Scheduled: ${DateFormat('MM/dd HH:mm').format(camp.scheduledAt)}",
                    ),
                    trailing: camp.status == 'Deal Won'
                        ? const Icon(Icons.check_circle, color: Colors.green)
                        : null,
                    children: [
                      Padding(
                        padding: const EdgeInsets.all(16.0),
                        child: Column(
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                              children: [
                                OutlinedButton.icon(
                                  icon: const Icon(Icons.send),
                                  label: const Text("Send Text"),
                                  onPressed: () async {
                                    if (camp.channel ==
                                        CampaignChannel.whatsapp) {
                                      final url =
                                          "https://wa.me/${camp.clientPhone.replaceAll('+', '')}?text=${Uri.encodeComponent(camp.message)}";
                                      if (await canLaunchUrl(Uri.parse(url))) {
                                        launchUrl(Uri.parse(url));
                                      }
                                    } else if (camp.channel ==
                                        CampaignChannel.sms) {
                                      final url =
                                          "sms:${camp.clientPhone}?body=${Uri.encodeComponent(camp.message)}";
                                      if (await canLaunchUrl(Uri.parse(url))) {
                                        launchUrl(Uri.parse(url));
                                      }
                                    }
                                  },
                                ),
                                ElevatedButton.icon(
                                  icon: const Icon(Icons.share),
                                  label: const Text("Share PDF"),
                                  onPressed: () async {
                                    final provider =
                                        Provider.of<AppDataProvider>(
                                          context,
                                          listen: false,
                                        );
                                    final pdfData = await provider.generatePdf(
                                      camp.quotationRef,
                                    );

                                    await Printing.sharePdf(
                                      bytes: pdfData,
                                      filename: 'quote_${camp.quotationId}.pdf',
                                    );
                                  },
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            if (camp.status != 'Deal Won')
                              ElevatedButton(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: Colors.green,
                                  foregroundColor: Colors.white,
                                ),
                                child: const Text("MARK AS SALES CLOSED"),
                                onPressed: () {
                                  Provider.of<AppDataProvider>(
                                    context,
                                    listen: false,
                                  ).markQuoteAsClosed(camp.quotationId);
                                },
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
    );
  }
}

class CreateQuoteScreen extends StatefulWidget {
  const CreateQuoteScreen({super.key});
  @override
  State<CreateQuoteScreen> createState() => _CreateQuoteScreenState();
}

class _CreateQuoteScreenState extends State<CreateQuoteScreen> {
  Client? _selectedClient;
  final List<QuotationItem> _items = [];

  final TextEditingController _aiController = TextEditingController();
  final TextEditingController _customPromptController = TextEditingController();
  final FocusNode _aiFieldFocus = FocusNode();
  DateTime _emailTime = DateTime.now().add(const Duration(minutes: 10));
  DateTime _whatsappTime = DateTime.now().add(const Duration(days: 2));
  DateTime _smsTime = DateTime.now().add(const Duration(days: 5));

  void _onClientChanged(Client? client) {
    if (client == null) return;
    setState(() {
      _selectedClient = client;
      _items.clear();
      _aiController.text = "Generating context...";
    });
    final prompt =
        "Write a professional 2-sentence sales greeting for a client named '${client.name}' who is a '${client.type.name}' located in '${client.region}'.";
    _fetchAIContext(prompt);
  }

  Future<void> _fetchAIContext(String prompt) async {
    final provider = Provider.of<AppDataProvider>(context, listen: false);
    final text = await provider.generateAIContent(
      prompt,
      client: _selectedClient,
      sanitizationFields: _selectedClient?.aiFields,
    );
    if (mounted) {
      setState(() {
        _aiController.text = text;
      });
    }
  }

  void _addItem(Product product) {
    final provider = Provider.of<AppDataProvider>(context, listen: false);
    final discount = provider.calculateSmartDiscount(_selectedClient!.type);
    setState(
      () => _items.add(
        QuotationItem(product: product, discountPercent: discount),
      ),
    );
    Navigator.pop(context);
  }



  Future<void> _pickDateTime(CampaignChannel channel) async {
    final DateTime initialDate = channel == CampaignChannel.email
        ? _emailTime
        : channel == CampaignChannel.whatsapp
        ? _whatsappTime
        : _smsTime;
    final DateTime? pickedDate = await showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (pickedDate == null) return;
    if (!mounted) return;
    final TimeOfDay? pickedTime = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(initialDate),
    );
    if (pickedTime == null) return;
    final DateTime finalDateTime = DateTime(
      pickedDate.year,
      pickedDate.month,
      pickedDate.day,
      pickedTime.hour,
      pickedTime.minute,
    );
    setState(() {
      if (channel == CampaignChannel.email) _emailTime = finalDateTime;
      if (channel == CampaignChannel.whatsapp) _whatsappTime = finalDateTime;
      if (channel == CampaignChannel.sms) _smsTime = finalDateTime;
    });
  }

  @override
  Widget build(BuildContext context) {
    final provider = Provider.of<AppDataProvider>(context);

    return Scaffold(
      appBar: AppBar(title: const Text("New Smart Quote")),
      body: Column(
        children: [
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    "Customer Profile",
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<Client>(
                    decoration: const InputDecoration(
                      border: OutlineInputBorder(),
                      contentPadding: EdgeInsets.symmetric(horizontal: 12),
                    ),
                    hint: const Text("Select Client"),
                    value: _selectedClient,
                    items: provider.clients
                        .map(
                          (c) =>
                              DropdownMenuItem(value: c, child: Text(c.name)),
                        )
                        .toList(),
                    onChanged: _onClientChanged,
                  ),
                  const SizedBox(height: 20),
                  if (_selectedClient != null) ...[
                    TextFormField(
                      controller: _aiController,
                      focusNode: _aiFieldFocus,
                      maxLines: 3,
                      decoration: InputDecoration(
                        filled: true,
                        fillColor: Colors.amber.shade50,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _customPromptController,
                            decoration: const InputDecoration(
                              hintText: "Ask AI to change text...",
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ),
                        ElevatedButton(
                          onPressed: () =>
                              _fetchAIContext(_customPromptController.text),
                          child: const Text("Ask AI"),
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 20),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        "Line Items",
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                      if (_selectedClient != null)
                        TextButton.icon(
                          icon: const Icon(Icons.add),
                          label: const Text("Add Product"),
                          onPressed: () =>
                              _showProductPicker(context, provider),
                        ),
                    ],
                  ),
                  ..._items.asMap().entries.map(
                    (entry) {
                      final idx = entry.key;
                      final item = entry.value;
                      return Card(
                        child: ListTile(
                          title: Text(item.product.name),
                          subtitle: Text("Price: ₹${item.unitPrice.toStringAsFixed(2)} + Taxes"),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              SizedBox(
                                width: 80,
                                child: TextFormField(
                                  initialValue: item.discountPercent.toStringAsFixed(1),
                                  keyboardType: TextInputType.number,
                                  decoration: const InputDecoration(
                                    labelText: "Disc %",
                                    isDense: true,
                                    border: OutlineInputBorder(),
                                  ),
                                  onChanged: (val) {
                                    setState(() {
                                      _items[idx].discountPercent = double.tryParse(val) ?? 0;
                                    });
                                  },
                                ),
                              ),
                              const SizedBox(width: 8),
                              SizedBox(
                                width: 70,
                                child: Text("₹${item.finalTotal.toStringAsFixed(1)}", style: const TextStyle(fontWeight: FontWeight.bold)),
                              ),
                              IconButton(
                                icon: const Icon(Icons.delete, size: 20, color: Colors.red),
                                onPressed: () => setState(() => _items.removeAt(idx)),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 20),
                  _buildDateSelector(
                    "Email",
                    Icons.email,
                    Colors.blue,
                    _emailTime,
                    CampaignChannel.email,
                  ),
                  _buildDateSelector(
                    "WhatsApp",
                    Icons.chat,
                    Colors.green,
                    _whatsappTime,
                    CampaignChannel.whatsapp,
                  ),
                  _buildDateSelector(
                    "SMS",
                    Icons.message,
                    Colors.orange,
                    _smsTime,
                    CampaignChannel.sms,
                  ),
                ],
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (_items.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12.0),
                    child: Text(
                      "Final Total (incl. Taxes & Charges): ₹${_items.fold<double>(0, (sum, i) => sum + i.finalTotal).toStringAsFixed(2)}",
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.indigo),
                    ),
                  ),
                SizedBox(
                  width: double.infinity,
                  height: 50,
                  child: ElevatedButton(
                    onPressed: (_selectedClient == null || _items.isEmpty)
                  ? null
                  : () {
                      // Check discount approval
                      final maxDisc = _items.map((i) => i.discountPercent).reduce((a, b) => a > b ? a : b);
                      final userLimit = provider.getDiscountLimit(provider.currentUser?.username ?? '');
                      final isManager = provider.currentUser?.role == UserRole.manager || provider.currentUser?.role == UserRole.botManager;

                      final quoteId = "Q-${Random().nextInt(10000)}";

                      if (!isManager && maxDisc > userLimit) {
                        // Needs approval - create quote as 'Pending Approval' and request
                        final quote = Quotation(
                          id: quoteId,
                          client: _selectedClient!,
                          items: List.from(_items),
                          date: DateTime.now(),
                          aiGeneratedNote: _aiController.text,
                          status: 'Pending Discount Approval',
                        );
                        provider.createQuotation(
                          quote,
                          {
                            CampaignChannel.email: _emailTime,
                            CampaignChannel.whatsapp: _whatsappTime,
                            CampaignChannel.sms: _smsTime,
                          },
                        );
                        provider.requestDiscountApproval(
                          quoteId: quoteId,
                          clientName: _selectedClient!.name,
                          requestedDiscount: maxDisc,
                          approvedLimit: userLimit,
                          totalAmount: quote.totalAmount,
                        );
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text("Discount ${maxDisc.toStringAsFixed(1)}% exceeds your limit (${userLimit.toStringAsFixed(1)}%). Sent for manager approval.")),
                        );
                        Navigator.pop(context);
                      } else {
                        // Within limit or is manager - proceed normally
                        provider.createQuotation(
                          Quotation(
                            id: quoteId,
                            client: _selectedClient!,
                            items: List.from(_items),
                            date: DateTime.now(),
                            aiGeneratedNote: _aiController.text,
                          ),
                          {
                            CampaignChannel.email: _emailTime,
                            CampaignChannel.whatsapp: _whatsappTime,
                            CampaignChannel.sms: _smsTime,
                          },
                        );
                        Navigator.pop(context);
                      }
                    },
              child: const Text("FINALIZE & SCHEDULE"),
            ),
            ),
            ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDateSelector(
    String title,
    IconData icon,
    Color color,
    DateTime selectedDate,
    CampaignChannel channel,
  ) {
    return Card(
      child: ListTile(
        leading: Icon(icon, color: color),
        title: Text(title),
        subtitle: Text(DateFormat('MM/dd HH:mm').format(selectedDate)),
        trailing: const Icon(Icons.edit_calendar),
        onTap: () => _pickDateTime(channel),
      ),
    );
  }

  void _showProductPicker(BuildContext context, AppDataProvider provider) {
    showModalBottomSheet(
      context: context,
      builder: (_) => ListView(
        padding: const EdgeInsets.all(16),
        children: provider.products
            .map(
              (p) => ListTile(
                title: Text(p.name),
                subtitle: Text("₹${p.basePrice}"),
                onTap: () => _addItem(p),
              ),
            )
            .toList(),
      ),
    );
  }

}

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _usernameCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  bool _isLoading = false;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.auto_awesome, size: 60, color: Colors.indigo),
              const SizedBox(height: 20),
              const Text(
                "Smart Quote AI",
                style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold),
              ),
              const Text(
                "Login to your account",
                style: TextStyle(color: Colors.grey),
              ),
              const SizedBox(height: 40),
              TextField(
                controller: _usernameCtrl,
                decoration: const InputDecoration(
                  labelText: "Username",
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _passwordCtrl,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: "Password",
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 24),
              _isLoading
                  ? const CircularProgressIndicator()
                  : ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        minimumSize: const Size(double.infinity, 50),
                        backgroundColor: Colors.indigo,
                        foregroundColor: Colors.white,
                      ),
                      onPressed: () async {
                        setState(() => _isLoading = true);
                        bool success = await Provider.of<AppDataProvider>(
                          context,
                          listen: false,
                        ).login(_usernameCtrl.text, _passwordCtrl.text);
                        if (!mounted) return;
                        setState(() => _isLoading = false);
                        if (!success) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text("Invalid Credentials"),
                            ),
                          );
                        }
                      },
                      child: const Text("LOGIN"),
                    ),
              const SizedBox(height: 12),
              TextButton(
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const SignUpScreen()),
                  );
                },
                child: const Text("Apply for Admin Access"),
              ),
              const SizedBox(height: 20),
            ],
          ),
        ),
      ),
    );
  }
}

class ManagerMessagesScreen extends StatefulWidget {
  final String type;
  const ManagerMessagesScreen({super.key, required this.type});
  @override
  State<ManagerMessagesScreen> createState() => _ManagerMessagesScreenState();
}

class _ManagerMessagesScreenState extends State<ManagerMessagesScreen> {
  List<Map<String, dynamic>> _messages = [];

  @override
  void initState() {
    super.initState();
    _loadMessages();
  }

  void _loadMessages() async {
    final provider = Provider.of<AppDataProvider>(context, listen: false);
    final msgs = await provider.getManagerMessages(type: widget.type);
    if (mounted) setState(() => _messages = msgs);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.type == 'review' ? 'Reviews' : 'Messages by Managers')),
      body: _messages.isEmpty ? const Center(child: Text("No records found.")) : ListView.builder(
        itemCount: _messages.length,
        itemBuilder: (context, index) {
          final msg = _messages[index];
          final provider = Provider.of<AppDataProvider>(context, listen: false);
          return Card(
            margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: ListTile(
              title: Text("To: ${msg['employee_id']}"),
              subtitle: Text(msg['content']),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text("From: ${msg['manager_id']}"),
                  const SizedBox(width: 8),
                  IconButton(
                    icon: const Icon(Icons.delete, color: Colors.red, size: 20),
                    onPressed: () async {
                      await provider.deleteManagerMessage(msg['id']);
                      _loadMessages();
                    },
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class SendManagerMessageScreen extends StatefulWidget {
  const SendManagerMessageScreen({super.key});
  @override
  State<SendManagerMessageScreen> createState() => _SendManagerMessageScreenState();
}

class _SendManagerMessageScreenState extends State<SendManagerMessageScreen> {
  final _contentCtrl = TextEditingController();
  String _selectedType = 'message';
  User? _selectedEmployee;
  List<User> _employees = [];

  @override
  void initState() {
    super.initState();
    _loadEmployees();
  }

  void _loadEmployees() async {
    final provider = Provider.of<AppDataProvider>(context, listen: false);
    final users = await provider.getUsersByRole(UserRole.employee);
    if (mounted) setState(() {
      _employees = users;
      if (users.isNotEmpty) _selectedEmployee = users.first;
    });
  }

  @override
  Widget build(BuildContext context) {
    final provider = Provider.of<AppDataProvider>(context);
    return Scaffold(
      appBar: AppBar(title: const Text("Send Review / Message")),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            DropdownButtonFormField<User>(
              value: _selectedEmployee,
              decoration: const InputDecoration(labelText: 'Select Employee'),
              items: _employees.map((e) => DropdownMenuItem(value: e, child: Text(e.username))).toList(),
              onChanged: (val) => setState(() => _selectedEmployee = val),
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<String>(
              value: _selectedType,
              decoration: const InputDecoration(labelText: 'Type'),
              items: const [
                DropdownMenuItem(value: 'message', child: Text('Message')),
                DropdownMenuItem(value: 'review', child: Text('Review'))
              ],
              onChanged: (val) => setState(() => _selectedType = val!),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _contentCtrl,
              maxLines: 4,
              decoration: const InputDecoration(labelText: 'Content', border: OutlineInputBorder()),
            ),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: () async {
                if (_selectedEmployee == null || _contentCtrl.text.isEmpty) return;
                await provider.sendManagerMessage(_selectedEmployee!.username, _selectedType, _contentCtrl.text);
                _contentCtrl.clear();
                if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Sent Successfully")));
              },
              child: const Text('Send'),
            )
          ],
        ),
      ),
    );
  }
}

class EmployeeMessagesScreen extends StatefulWidget {
  const EmployeeMessagesScreen({super.key});
  @override
  State<EmployeeMessagesScreen> createState() => _EmployeeMessagesScreenState();
}

class _EmployeeMessagesScreenState extends State<EmployeeMessagesScreen> {
  List<Map<String, dynamic>> _messages = [];

  @override
  void initState() {
    super.initState();
    _loadMessages();
  }

  void _loadMessages() async {
    final provider = Provider.of<AppDataProvider>(context, listen: false);
    if (provider.currentUser == null) return;
    final msgs = await provider.getManagerMessages(employeeId: provider.currentUser!.username);
    if (mounted) setState(() => _messages = msgs);
  }

  @override
  Widget build(BuildContext context) {
    final provider = Provider.of<AppDataProvider>(context, listen: false);
    return Scaffold(
      appBar: AppBar(title: const Text("Manager Messages & Reviews")),
      body: _messages.isEmpty ? const Center(child: Text("No messages yet.")) : ListView.builder(
        itemCount: _messages.length,
        itemBuilder: (context, index) {
          final msg = _messages[index];
          return Card(
            margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: ListTile(
              title: Text("Type: ${msg['type'].toString().toUpperCase()}"),
              subtitle: Text(msg['content']),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text("From: ${msg['manager_id']}"),
                  const SizedBox(width: 8),
                  IconButton(
                    icon: const Icon(Icons.delete, color: Colors.red, size: 20),
                    onPressed: () async {
                      await provider.deleteManagerMessage(msg['id']);
                      _loadMessages();
                    },
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

// ======================= NEW SCREENS =======================

class SignUpScreen extends StatefulWidget {
  const SignUpScreen({super.key});
  @override
  State<SignUpScreen> createState() => _SignUpScreenState();
}

class _SignUpScreenState extends State<SignUpScreen> {
  final _usernameCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  String _selectedRole = 'admin';
  bool _isLoading = false;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Sign Up Request")),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            children: [
              const Text("Request User Access", style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              const Text("Your request will be reviewed by the DevTeam.", style: TextStyle(color: Colors.grey)),
              const SizedBox(height: 30),
              TextField(controller: _usernameCtrl, decoration: const InputDecoration(labelText: "Username", border: OutlineInputBorder())),
              const SizedBox(height: 16),
              TextField(controller: _passwordCtrl, obscureText: true, decoration: const InputDecoration(labelText: "Password", border: OutlineInputBorder())),
              const SizedBox(height: 16),
              DropdownButtonFormField<String>(
                value: _selectedRole,
                decoration: const InputDecoration(labelText: "Role Requested", border: OutlineInputBorder()),
                items: const [
                  DropdownMenuItem(value: 'admin', child: Text("Admin")),
                  DropdownMenuItem(value: 'manager', child: Text("Manager")),
                ],
                onChanged: (v) => setState(() => _selectedRole = v!),
              ),
              const SizedBox(height: 24),
              _isLoading
                  ? const CircularProgressIndicator()
                  : ElevatedButton(
                      style: ElevatedButton.styleFrom(minimumSize: const Size(double.infinity, 50), backgroundColor: Colors.indigo, foregroundColor: Colors.white),
                      onPressed: () async {
                        if (_usernameCtrl.text.isEmpty || _passwordCtrl.text.isEmpty) return;
                        setState(() => _isLoading = true);
                        await Provider.of<AppDataProvider>(context, listen: false)
                            .createSignupRequest(_usernameCtrl.text, _passwordCtrl.text, _selectedRole);
                        if (!mounted) return;
                        setState(() => _isLoading = false);
                        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Request Submitted! Wait for DevTeam approval.")));
                        Navigator.pop(context);
                      },
                      child: const Text("SUBMIT REQUEST"),
                    ),
            ],
          ),
        ),
      ),
    );
  }
}

class DevTeamDashboardScreen extends StatefulWidget {
  const DevTeamDashboardScreen({super.key});
  @override
  State<DevTeamDashboardScreen> createState() => _DevTeamDashboardScreenState();
}

class _DevTeamDashboardScreenState extends State<DevTeamDashboardScreen> {
  List<Map<String, dynamic>> _requests = [];

  @override
  void initState() {
    super.initState();
    _loadRequests();
  }

  void _loadRequests() async {
    final provider = Provider.of<AppDataProvider>(context, listen: false);
    final reqs = await provider.getSignupRequests();
    if (mounted) setState(() => _requests = reqs);
  }

  @override
  Widget build(BuildContext context) {
    final provider = Provider.of<AppDataProvider>(context, listen: false);
    return Scaffold(
      appBar: AppBar(
        title: const Text("DevTeam - Signup Requests"),
        actions: [
          IconButton(icon: const Icon(Icons.logout), onPressed: () => provider.logout()),
        ],
      ),
      body: _requests.isEmpty
          ? const Center(child: Text("No pending requests."))
          : ListView.builder(
              itemCount: _requests.length,
              itemBuilder: (context, index) {
                final req = _requests[index];
                return Card(
                  margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  child: ListTile(
                    title: Text("User: ${req['username']}"),
                    subtitle: Text("Role: ${req['role_requested']} | Status: ${req['status']}"),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          icon: const Icon(Icons.check_circle, color: Colors.green),
                          tooltip: "Approve",
                          onPressed: () async {
                            await provider.resolveSignupRequest(req['id'], true);
                            _loadRequests();
                            if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Approved!")));
                          },
                        ),
                        IconButton(
                          icon: const Icon(Icons.cancel, color: Colors.red),
                          tooltip: "Deny",
                          onPressed: () async {
                            await provider.resolveSignupRequest(req['id'], false);
                            _loadRequests();
                            if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Denied.")));
                          },
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }
}

class UserProfileScreen extends StatefulWidget {
  const UserProfileScreen({super.key});
  @override
  State<UserProfileScreen> createState() => _UserProfileScreenState();
}

class _UserProfileScreenState extends State<UserProfileScreen> {
  final _emailCtrl = TextEditingController();
  final _appPassCtrl = TextEditingController();
  final _twilioSidCtrl = TextEditingController();
  final _twilioAuthCtrl = TextEditingController();
  final _twilioPhoneCtrl = TextEditingController();
  bool _showEmailGuide = false;
  bool _showTwilioGuide = false;

  @override
  void initState() {
    super.initState();
    final provider = Provider.of<AppDataProvider>(context, listen: false);
    _emailCtrl.text = provider.currentUser?.emailConfig ?? '';
    _appPassCtrl.text = provider.currentUser?.googleAppPass ?? '';
    _twilioSidCtrl.text = provider.currentUser?.twilioSid ?? '';
    _twilioAuthCtrl.text = provider.currentUser?.twilioAuth ?? '';
    _twilioPhoneCtrl.text = provider.currentUser?.twilioPhone ?? '';
  }

  @override
  Widget build(BuildContext context) {
    final provider = Provider.of<AppDataProvider>(context, listen: false);
    return Scaffold(
      appBar: AppBar(title: const Text("User Profile & Config")),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text("Logged in as: ${provider.currentUser?.username ?? 'N/A'}", style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                  Text("Role: ${provider.currentUser?.role.name ?? 'N/A'}"),
                ],
              ),
            ),
          ),
          // ===== EMAIL CONFIG =====
          const SizedBox(height: 20),
          const Text("📧 Configure Email (Gmail SMTP)", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
          const SizedBox(height: 10),
          TextField(controller: _emailCtrl, decoration: const InputDecoration(labelText: "Your Gmail Address", border: OutlineInputBorder(), hintText: "e.g. yourname@gmail.com")),
          const SizedBox(height: 12),
          TextField(controller: _appPassCtrl, obscureText: true, decoration: const InputDecoration(labelText: "Google App Password", border: OutlineInputBorder(), hintText: "16-character app password")),
          const SizedBox(height: 12),
          ElevatedButton.icon(
            onPressed: () async {
              await provider.updateUserProfile(
                _emailCtrl.text, _appPassCtrl.text,
                twilioSid: _twilioSidCtrl.text.isEmpty ? null : _twilioSidCtrl.text,
                twilioAuth: _twilioAuthCtrl.text.isEmpty ? null : _twilioAuthCtrl.text,
                twilioPhone: _twilioPhoneCtrl.text.isEmpty ? null : _twilioPhoneCtrl.text,
              );
              if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Mail configured successfully!")));
            },
            icon: const Icon(Icons.save),
            label: const Text("Save Mail Config"),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () async {
              if (_emailCtrl.text.isEmpty || _appPassCtrl.text.isEmpty) {
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Enter email and app password first")));
                return;
              }
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Sending test email...")));
              final result = await provider.sendTestEmail(_emailCtrl.text, _appPassCtrl.text);
              if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(result ? "✅ Test email sent successfully!" : "❌ Test email failed. Check credentials.")));
            },
            icon: const Icon(Icons.outgoing_mail, color: Colors.green),
            label: const Text("Test Email"),
          ),
          const SizedBox(height: 8),
          TextButton.icon(
            onPressed: () => setState(() => _showEmailGuide = !_showEmailGuide),
            icon: Icon(_showEmailGuide ? Icons.expand_less : Icons.expand_more),
            label: const Text("How to Generate Google App Password?"),
          ),
          if (_showEmailGuide)
            Card(
              color: Colors.blue.shade50,
              child: const Padding(
                padding: EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text("Steps to Generate a Google App Password:", style: TextStyle(fontWeight: FontWeight.bold)),
                    SizedBox(height: 8),
                    Text("1. Go to your Google Account (myaccount.google.com)."),
                    Text("2. Navigate to Security > 2-Step Verification."),
                    Text("3. Enable 2-Step Verification if not already enabled."),
                    Text("4. Once enabled, scroll down to 'App passwords'."),
                    Text("5. Select 'Mail' as the app and your device."),
                    Text("6. Click 'Generate'. A 16-character password appears."),
                    Text("7. Copy that password and paste it above."),
                    SizedBox(height: 8),
                    Text("Note: This is NOT your regular Google password.", style: TextStyle(fontWeight: FontWeight.bold, color: Colors.red)),
                  ],
                ),
              ),
            ),
          // ===== TWILIO CONFIG =====
          const SizedBox(height: 24),
          const Divider(),
          const SizedBox(height: 12),
          const Text("📱 Configure SMS & WhatsApp (Twilio)", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
          const Text("Background SMS and WhatsApp messages will be sent automatically when you create a quote.", style: TextStyle(color: Colors.grey, fontSize: 13)),
          const SizedBox(height: 12),
          TextField(controller: _twilioSidCtrl, decoration: const InputDecoration(labelText: "Twilio Account SID", border: OutlineInputBorder(), hintText: "ACxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx")),
          const SizedBox(height: 12),
          TextField(controller: _twilioAuthCtrl, obscureText: true, decoration: const InputDecoration(labelText: "Twilio Auth Token", border: OutlineInputBorder(), hintText: "Your Twilio auth token")),
          const SizedBox(height: 12),
          TextField(controller: _twilioPhoneCtrl, decoration: const InputDecoration(labelText: "Twilio Phone Number", border: OutlineInputBorder(), hintText: "+91XXXXXXXXXX (E.164 format)")),
          const SizedBox(height: 12),
          ElevatedButton.icon(
            onPressed: () async {
              await provider.updateUserProfile(
                _emailCtrl.text, _appPassCtrl.text,
                twilioSid: _twilioSidCtrl.text.isEmpty ? null : _twilioSidCtrl.text,
                twilioAuth: _twilioAuthCtrl.text.isEmpty ? null : _twilioAuthCtrl.text,
                twilioPhone: _twilioPhoneCtrl.text.isEmpty ? null : _twilioPhoneCtrl.text,
              );
              if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Twilio configured!")));
            },
            icon: const Icon(Icons.save),
            label: const Text("Save Twilio Config"),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () async {
              if (_twilioSidCtrl.text.isEmpty || _twilioAuthCtrl.text.isEmpty || _twilioPhoneCtrl.text.isEmpty) {
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Enter all Twilio fields first")));
                return;
              }
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Sending test SMS...")));
              final result = await provider.sendTestSMS(_twilioSidCtrl.text, _twilioAuthCtrl.text, _twilioPhoneCtrl.text, _twilioPhoneCtrl.text);
              if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(result ? "✅ Test SMS sent!" : "❌ Test SMS failed. Check Twilio credentials.")));
            },
            icon: const Icon(Icons.sms, color: Colors.green),
            label: const Text("Test SMS / WhatsApp"),
          ),
          const SizedBox(height: 8),
          TextButton.icon(
            onPressed: () => setState(() => _showTwilioGuide = !_showTwilioGuide),
            icon: Icon(_showTwilioGuide ? Icons.expand_less : Icons.expand_more),
            label: const Text("How to get Twilio API Keys? (SMS & WhatsApp)"),
          ),
          if (_showTwilioGuide)
            Card(
              color: Colors.green.shade50,
              child: const Padding(
                padding: EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text("Steps to get Twilio API Keys for SMS:", style: TextStyle(fontWeight: FontWeight.bold)),
                    SizedBox(height: 8),
                    Text("1. Go to twilio.com and create a free account."),
                    Text("2. Verify your email and phone number."),
                    Text("3. From the Console Dashboard, copy your Account SID."),
                    Text("4. Copy your Auth Token (click 'Show' to reveal it)."),
                    Text("5. Get a Twilio phone number (free trial gives one)."),
                    Text("6. Paste all 3 values above and save."),
                    SizedBox(height: 12),
                    Text("Steps to enable WhatsApp:", style: TextStyle(fontWeight: FontWeight.bold)),
                    SizedBox(height: 8),
                    Text("1. In Twilio Console, go to Messaging > Try it Out > Send a WhatsApp message."),
                    Text("2. Follow the sandbox setup: send 'join <your-sandbox-word>' from your WhatsApp to the Twilio sandbox number."),
                    Text("3. Once connected, the app will send WhatsApp messages via 'whatsapp:<your-twilio-number>'."),
                    Text("4. For production, apply for a WhatsApp Business Profile via Twilio."),
                    SizedBox(height: 8),
                    Text("Note: Free trial accounts can only send to verified numbers.", style: TextStyle(fontWeight: FontWeight.bold, color: Colors.orange)),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class ManageClientScreen extends StatefulWidget {
  const ManageClientScreen({super.key});
  @override
  State<ManageClientScreen> createState() => _ManageClientScreenState();
}

class _ManageClientScreenState extends State<ManageClientScreen> {
  @override
  Widget build(BuildContext context) {
    final provider = Provider.of<AppDataProvider>(context);
    final clients = provider.clients;
    final isManager = provider.currentUser?.role == UserRole.manager || provider.currentUser?.role == UserRole.botManager;

    return Scaffold(
      appBar: AppBar(title: const Text("Manage Clients")),
      body: clients.isEmpty
          ? const Center(child: Text("No clients found. Add clients in Manage Data."))
          : ListView.builder(
              itemCount: clients.length,
              itemBuilder: (context, index) {
                final client = clients[index];
                return Card(
                  margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  child: ExpansionTile(
                    leading: const Icon(Icons.business),
                    title: Text(client.name),
                    subtitle: Text("${client.type.name} | ${client.region}"),
                    children: [
                      Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text("Email: ${client.email}"),
                            Text("Phone: ${client.phone}"),
                            if (client.gst != null) Text("GST: ${client.gst}"),
                            if (client.pan != null) Text("PAN: ${client.pan}"),
                            if (client.industry != null) Text("Industry: ${client.industry}"),
                            if (client.clientScale != null) Text("Scale: ${client.clientScale}"),
                            if (client.priority != null) Text("Priority: ${client.priority}"),
                            if (client.yearsInBusiness != null) Text("Years in Biz: ${client.yearsInBusiness}"),
                            const Divider(),
                            const Text("Campaign Status", style: TextStyle(fontWeight: FontWeight.bold)),
                            ...provider.campaigns
                                .where((c) => c.clientName == client.name)
                                .map((c) => ListTile(
                                      dense: true,
                                      title: Text("${c.channel.name.toUpperCase()} - ${c.status}"),
                                      subtitle: Text("Scheduled: ${DateFormat('dd MMM yyyy HH:mm').format(c.scheduledAt)}"),
                                    )),
                            if (provider.campaigns.where((c) => c.clientName == client.name).isEmpty)
                              const Text("No campaigns yet.", style: TextStyle(color: Colors.grey)),
                            const Divider(),
                            const Text("Previous Sales", style: TextStyle(fontWeight: FontWeight.bold)),
                            ...provider.quotations
                                .where((q) => q.client.id == client.id)
                                .map((q) => ListTile(
                                      dense: true,
                                      title: Text("Quote #${q.id} - ₹${q.totalAmount.toStringAsFixed(2)}"),
                                      subtitle: Text("Date: ${DateFormat('dd MMM yyyy').format(q.date)} | Status: ${q.status}"),
                                    )),
                            if (provider.quotations.where((q) => q.client.id == client.id).isEmpty)
                              const Text("No sales yet.", style: TextStyle(color: Colors.grey)),
                            const Divider(),
                            const Text("Conversation Summaries", style: TextStyle(fontWeight: FontWeight.bold)),
                            _ConversationList(clientId: client.id, isManager: isManager),
                            const SizedBox(height: 8),
                            _AddConversationWidget(clientId: client.id, onAdded: () => setState(() {})),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
    );
  }
}

class _ConversationList extends StatelessWidget {
  final String clientId;
  final bool isManager;
  const _ConversationList({required this.clientId, required this.isManager});

  @override
  Widget build(BuildContext context) {
    final provider = Provider.of<AppDataProvider>(context, listen: false);
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: provider.getClientConversations(clientId),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) return const LinearProgressIndicator();
        final convos = snapshot.data ?? [];
        if (convos.isEmpty) return const Text("No conversations logged.", style: TextStyle(color: Colors.grey));
        return Column(
          children: convos.map((c) => ListTile(
            dense: true,
            title: Text(c['summary']),
            subtitle: Text("${isManager ? 'By: ${c['employee_id']} | ' : ''}${c['created_at']}"),
          )).toList(),
        );
      },
    );
  }
}

class _AddConversationWidget extends StatefulWidget {
  final String clientId;
  final VoidCallback onAdded;
  const _AddConversationWidget({required this.clientId, required this.onAdded});
  @override
  State<_AddConversationWidget> createState() => _AddConversationWidgetState();
}

class _AddConversationWidgetState extends State<_AddConversationWidget> {
  final _ctrl = TextEditingController();

  @override
  Widget build(BuildContext context) {
    final provider = Provider.of<AppDataProvider>(context, listen: false);
    return Row(
      children: [
        Expanded(
          child: TextField(
            controller: _ctrl,
            decoration: const InputDecoration(hintText: "Add conversation summary...", border: OutlineInputBorder(), isDense: true),
          ),
        ),
        const SizedBox(width: 8),
        IconButton(
          icon: const Icon(Icons.send, color: Colors.indigo),
          onPressed: () async {
            if (_ctrl.text.isEmpty) return;
            await provider.addClientConversation(widget.clientId, _ctrl.text);
            _ctrl.clear();
            widget.onAdded();
          },
        ),
      ],
    );
  }
}

class DiscountApprovalsScreen extends StatefulWidget {
  const DiscountApprovalsScreen({super.key});
  @override
  State<DiscountApprovalsScreen> createState() => _DiscountApprovalsScreenState();
}

class _DiscountApprovalsScreenState extends State<DiscountApprovalsScreen> {
  @override
  Widget build(BuildContext context) {
    final provider = Provider.of<AppDataProvider>(context);
    final requests = provider.getPendingDiscountRequests();

    return Scaffold(
      appBar: AppBar(title: const Text("Discount Approval Requests")),
      body: requests.isEmpty
          ? const Center(child: Text("No pending discount requests."))
          : ListView.builder(
              itemCount: requests.length,
              itemBuilder: (context, index) {
                final req = requests[index];
                return Card(
                  margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  color: Colors.amber.shade50,
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text("Quote #${req['quote_id']}", style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                            Chip(
                              label: Text("${req['requested_discount']}%", style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                              backgroundColor: Colors.red,
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text("Employee: ${req['employee_id']}"),
                        Text("Client: ${req['client_name']}"),
                        Text("Requested Discount: ${req['requested_discount']}%"),
                        Text("Employee's Limit: ${req['approved_limit']}%"),
                        Text("Quote Total: \u20b9${(req['total_amount'] as num).toStringAsFixed(2)}"),
                        const SizedBox(height: 12),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            ElevatedButton.icon(
                              style: ElevatedButton.styleFrom(backgroundColor: Colors.green, foregroundColor: Colors.white),
                              icon: const Icon(Icons.check),
                              label: const Text("Approve"),
                              onPressed: () async {
                                await provider.resolveDiscountRequest(req['id'], true);
                                if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Discount approved! Quote updated.")));
                              },
                            ),
                            const SizedBox(width: 12),
                            ElevatedButton.icon(
                              style: ElevatedButton.styleFrom(backgroundColor: Colors.red, foregroundColor: Colors.white),
                              icon: const Icon(Icons.close),
                              label: const Text("Deny"),
                              onPressed: () async {
                                await provider.resolveDiscountRequest(req['id'], false);
                                if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Discount denied.")));
                              },
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }
}
