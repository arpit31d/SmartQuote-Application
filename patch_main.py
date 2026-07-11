import re

with open('lib/main.dart', 'r') as f:
    code = f.read()

# 1. Add UserRole and User
user_classes = """
enum UserRole { manager, salesperson }

class User {
  final String username;
  final String password;
  final UserRole role;
  User(this.username, this.password, this.role);
}

"""
code = code.replace("enum ClientType", user_classes + "enum ClientType")

# 2. Update SmartQuoteApp home
home_replacement = """
      home: Consumer<AppDataProvider>(
        builder: (context, provider, child) {
          return provider.currentUser == null ? const LoginScreen() : const MainNavigationShell();
        },
      ),
"""
code = re.sub(r"home:\s*const MainNavigationShell\(\),", home_replacement.strip(), code)

# 3. DB Manager creates tables and handles history
db_tables_old = """    await _connection!.query('''
      CREATE TABLE IF NOT EXISTS quotations ("""
db_tables_new = """    await _connection!.query('''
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
      CREATE TABLE IF NOT EXISTS quotations ("""
code = code.replace(db_tables_old, db_tables_new)

# 4. AppDataProvider login and context logic
provider_start = "class AppDataProvider extends ChangeNotifier {"
provider_new = """class AppDataProvider extends ChangeNotifier {
  User? currentUser;

  Future<bool> login(String username, String password) async {
    final conn = DatabaseManager().connection;
    if (conn == null) return false;
    var results = await conn.query('SELECT role FROM users WHERE username = ? AND password = ?', [username, password]);
    if (results.isNotEmpty) {
      String roleStr = results.first['role'].toString();
      UserRole role = roleStr == 'manager' ? UserRole.manager : UserRole.salesperson;
      currentUser = User(username, password, role);
      notifyListeners();
      return true;
    }
    return false;
  }

  void logout() {
    currentUser = null;
    notifyListeners();
  }

  Future<void> saveMessageToHistory(String message) async {
    final conn = DatabaseManager().connection;
    if (conn == null || currentUser == null) return;
    await conn.query('INSERT INTO message_history (salesperson_id, message, created_at) VALUES (?, ?, ?)', [currentUser!.username, message, DateTime.now().toUtc()]);
  }

  Future<List<String>> getMessageHistory() async {
    final conn = DatabaseManager().connection;
    if (conn == null || currentUser == null) return [];
    var results = await conn.query('SELECT message FROM message_history WHERE salesperson_id = ? ORDER BY created_at DESC LIMIT 3', [currentUser!.username]);
    return results.map((row) => row['message'].toString()).toList();
  }
"""
code = code.replace(provider_start, provider_new)

# 5. Inject history into generateAIContent
generate_ai_old = """  Future<String> generateAIContent(String promptInput) async {
    try {
      final response = await http.post("""
generate_ai_new = """  Future<String> generateAIContent(String promptInput) async {
    try {
      List<String> history = await getMessageHistory();
      String historyContext = history.isNotEmpty ? "\\n\\nPast messages from this salesperson for tone reference:\\n" + history.join("\\n---\\n") : "";
      String finalPrompt = promptInput + historyContext;

      final response = await http.post(\n"""
code = code.replace(generate_ai_old, generate_ai_new)

# Also update the body text to use finalPrompt
code = code.replace('{"text": promptInput}', '{"text": finalPrompt}')

# 6. Save message history when quote is created
create_quote_old = "_campaigns.sort((a, b) => a.scheduledAt.compareTo(b.scheduledAt));"
create_quote_new = """_campaigns.sort((a, b) => a.scheduledAt.compareTo(b.scheduledAt));
    saveMessageToHistory(fullMessage);"""
code = code.replace(create_quote_old, create_quote_new)

# 7. Add Logout button to Dashboard
dash_appbar_old = 'appBar: AppBar(title: const Text("Dashboard")),'
dash_appbar_new = """appBar: AppBar(
        title: const Text("Dashboard"),
        actions: [
          IconButton(
            icon: const Icon(Icons.logout),
            onPressed: () => Provider.of<AppDataProvider>(context, listen: false).logout(),
          )
        ],
      ),"""
code = code.replace(dash_appbar_old, dash_appbar_new)

# 8. Hide Analytics for Salesperson
nav_build_old = """  @override
  Widget build(BuildContext context) {"""
nav_build_new = """  @override
  Widget build(BuildContext context) {
    final user = Provider.of<AppDataProvider>(context).currentUser;
    final isManager = user?.role == UserRole.manager;
"""
code = code.replace(nav_build_old, nav_build_new)

# The destinations and screens handling
screens_dec = "static const List<Widget> _screens ="
screens_idx = code.find(screens_dec)
if screens_idx != -1:
    end_idx = code.find("];", screens_idx) + 2
    code = code[:screens_idx] + "List<Widget> get _screens => [\n    const DashboardScreen(),\n    const CampaignsScreen(),\n    const ManageDataScreen(),\n    if (Provider.of<AppDataProvider>(context).currentUser?.role == UserRole.manager) const AnalyticsScreen(),\n  ];" + code[end_idx:]

destinations_target = "destinations: const ["
destinations_new = """destinations: [
                const NavigationRailDestination(icon: Icon(Icons.dashboard), label: Text('Dashboard')),
                const NavigationRailDestination(icon: Icon(Icons.campaign), label: Text('Campaigns')),
                const NavigationRailDestination(icon: Icon(Icons.data_usage), label: Text('Manage Data')),
                if (isManager) const NavigationRailDestination(icon: Icon(Icons.analytics), label: Text('Analytics')),
              ],"""
code = re.sub(r'destinations:\s*const\s*\[.*?\]\,', destinations_new, code, flags=re.DOTALL)

items_target = "items: const ["
items_new = """items: [
                const BottomNavigationBarItem(icon: Icon(Icons.dashboard), label: 'Home'),
                const BottomNavigationBarItem(icon: Icon(Icons.campaign), label: 'Campgn'),
                const BottomNavigationBarItem(icon: Icon(Icons.data_usage), label: 'Data'),
                if (isManager) const BottomNavigationBarItem(icon: Icon(Icons.analytics), label: 'Stats'),
              ],"""
code = re.sub(r'items:\s*const\s*\[.*?\]\,', items_new, code, flags=re.DOTALL)

# Now fix the constructor issue in NavigationRail if any (done above by replacing const)

# 9. Add LoginScreen at the end of the file
login_screen = """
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
              const Text("Smart Quote AI", style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold)),
              const Text("Login to your account", style: TextStyle(color: Colors.grey)),
              const SizedBox(height: 40),
              TextField(
                controller: _usernameCtrl,
                decoration: const InputDecoration(labelText: "Username", border: OutlineInputBorder()),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _passwordCtrl,
                obscureText: true,
                decoration: const InputDecoration(labelText: "Password", border: OutlineInputBorder()),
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
                        bool success = await Provider.of<AppDataProvider>(context, listen: false)
                            .login(_usernameCtrl.text, _passwordCtrl.text);
                        if (!mounted) return;
                        setState(() => _isLoading = false);
                        if (!success) {
                          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Invalid Credentials")));
                        }
                      },
                      child: const Text("LOGIN"),
                    ),
              const SizedBox(height: 20),
              const Text("Sample Accounts:\\nManager: admin / admin123\\nSales: sales / sales123", textAlign: TextAlign.center, style: TextStyle(color: Colors.grey)),
            ],
          ),
        ),
      ),
    );
  }
}
"""
code += login_screen

with open('lib/main.dart', 'w') as f:
    f.write(code)

