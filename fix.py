import re

with open('lib/main.dart', 'r') as f:
    text = f.read()

# Remove unused user/isManager from build methods BUT keep it in _MainNavigationShellState
parts = text.split('class _MainNavigationShellState')
part1 = parts[0].replace(
'''    final user = Provider.of<AppDataProvider>(context).currentUser;
    final isManager = user?.role == UserRole.manager;
''', '')

part2 = parts[1]
# Split part2 after _MainNavigationShellState build method
parts2 = part2.split('class DashboardScreen')
# Keep first section inside parts2[0] intact.
part3 = parts2[1].replace(
'''    final user = Provider.of<AppDataProvider>(context).currentUser;
    final isManager = user?.role == UserRole.manager;
''', '')

text = part1 + 'class _MainNavigationShellState' + parts2[0] + 'class DashboardScreen' + part3

# Unused variable total
text = text.replace('double total = _items.fold(0, (sum, item) => sum + item.total);', '')

# _StatBox camel case
text = text.replace('Widget _StatBox(', 'Widget _statBox(')
text = text.replace('_StatBox(', '_statBox(')

# withOpacity to withAlpha or just omit for now, let's keep it but it's an Info. 
# unused _isAiLoading
text = text.replace('bool _isAiLoading = false;', '')
text = text.replace('setState(() => _isAiLoading = true);', '')
text = text.replace('_isAiLoading = false;', '')

# Fix BuildContext warning in Provider generatePdf sharing
text = text.replace(
'''                                    final pdfData =
                                        await Provider.of<AppDataProvider>(
                                          context,
                                          listen: false,
                                        ).generatePdf(camp.quotationRef);''',
'''                                    final provider = Provider.of<AppDataProvider>(context, listen: false);
                                    final pdfData = await provider.generatePdf(camp.quotationRef);
'''
)

with open('lib/main.dart', 'w') as f:
    f.write(text)

