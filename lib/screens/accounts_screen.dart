
import 'package:flutter/material.dart';

class AccountsScreen extends StatefulWidget {
  const AccountsScreen({super.key});

  @override
  State<AccountsScreen> createState() => _AccountsScreenState();
}

class _AccountsScreenState extends State<AccountsScreen> {
  static const Color background = Color(0xFF071224);
  static const Color panel = Color(0xFF101F36);
  static const Color blue = Color(0xFF168CFF);
  static const Color muted = Color(0xFF8FA5C2);

  final List<Map<String, String>> _accounts = [];
  int _activeIndex = -1;

  void _showAddMenu() {
    showModalBottomSheet(
      context: context,
      backgroundColor: panel,
      builder: (sheetContext) {
        final options = [
          'Create Account',
          'Import Trial',
          'Import Code',
          'V2RAY Import',
        ];

        final icons = [
          Icons.person_add_alt_1,
          Icons.card_giftcard,
          Icons.qr_code,
          Icons.link,
        ];

        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Add Account',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 15),
                for (int i = 0; i < options.length; i++)
                  ListTile(
                    leading: Icon(icons[i], color: blue),
                    title: Text(
                      options[i],
                      style: const TextStyle(color: Colors.white),
                    ),
                    trailing: const Icon(
                      Icons.chevron_right,
                      color: muted,
                    ),
                    onTap: () {
                      Navigator.pop(sheetContext);
                      _openOption(options[i]);
                    },
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _openOption(String option) {
    if (option == 'Create Account') {
      _showCreateDialog();
      return;
    }

    final controller = TextEditingController();

    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: panel,
        title: Text(
          option,
          style: const TextStyle(color: Colors.white),
        ),
        content: TextField(
          controller: controller,
          style: const TextStyle(color: Colors.white),
          decoration: InputDecoration(
            hintText: option == 'Import Trial'
                ? 'Enter PRIME- code'
                : option == 'Import Code'
                    ? 'Paste PrimeNetVPN:// code'
                    : 'Paste V2Ray link',
            hintStyle: const TextStyle(color: muted),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(dialogContext);
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    '$option will be connected to the import '
                    'and validation services next.',
                  ),
                ),
              );
            },
            child: const Text('Continue'),
          ),
        ],
      ),
    );
  }

  void _showCreateDialog() {
    final nameController = TextEditingController();

    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: panel,
        title: const Text(
          'Create Account',
          style: TextStyle(color: Colors.white),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            DropdownButtonFormField<String>(
              value: 'SSH',
              dropdownColor: panel,
              style: const TextStyle(color: Colors.white),
              decoration: const InputDecoration(
                labelText: 'Service',
                labelStyle: TextStyle(color: muted),
              ),
              items: ['SSH', 'XRAY'].map((service) {
                return DropdownMenuItem(
                  value: service,
                  child: Text(service),
                );
              }).toList(),
              onChanged: (value) {},
            ),
            const SizedBox(height: 15),
            TextField(
              controller: nameController,
              style: const TextStyle(color: Colors.white),
              decoration: const InputDecoration(
                labelText: 'Account name',
                labelStyle: TextStyle(color: muted),
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              'Protocol and connection settings will be '
              'configured in the account editor.',
              style: TextStyle(
                color: muted,
                fontSize: 11,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              final name = nameController.text.trim();

              if (name.isEmpty) return;

              setState(() {
                _accounts.add({
                  'name': name,
                  'service': 'SSH',
                });
                _activeIndex = _accounts.length - 1;
              });

              Navigator.pop(dialogContext);
            },
            child: const Text('Create'),
          ),
        ],
      ),
    );
  }

  void _showAccountActions(int index) {
    final account = _accounts[index];

    showModalBottomSheet(
      context: context,
      backgroundColor: panel,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: Text(
                account['name']!,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                ),
              ),
              subtitle: const Text(
                'Account actions',
                style: TextStyle(color: muted),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.share, color: blue),
              title: const Text(
                'Share',
                style: TextStyle(color: Colors.white),
              ),
              onTap: () {
                Navigator.pop(sheetContext);
                _showShareOptions();
              },
            ),
            ListTile(
              leading: const Icon(Icons.edit, color: blue),
              title: const Text(
                'Edit',
                style: TextStyle(color: Colors.white),
              ),
              onTap: () {
                Navigator.pop(sheetContext);
                _showEditDialog(index);
              },
            ),
            ListTile(
              leading: const Icon(Icons.delete_outline, color: Colors.red),
              title: const Text(
                'Delete',
                style: TextStyle(color: Colors.white),
              ),
              onTap: () {
                Navigator.pop(sheetContext);
                _deleteAccount(index);
              },
            ),
          ],
        ),
      ),
    );
  }

  void _showShareOptions() {
    showModalBottomSheet(
      context: context,
      backgroundColor: panel,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const ListTile(
              title: Text(
                'Share Account',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.link, color: blue),
              title: const Text(
                'Share URL',
                style: TextStyle(color: Colors.white),
              ),
              onTap: () {
                Navigator.pop(sheetContext);
                _showComingSoon('Share URL');
              },
            ),
            ListTile(
              leading: const Icon(Icons.card_giftcard, color: blue),
              title: const Text(
                'Share TRIAL',
                style: TextStyle(color: Colors.white),
              ),
              onTap: () {
                Navigator.pop(sheetContext);
                _showComingSoon('Share TRIAL');
              },
            ),
          ],
        ),
      ),
    );
  }

  void _showEditDialog(int index) {
    final controller = TextEditingController(
      text: _accounts[index]['name'],
    );

    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: panel,
        title: const Text(
          'Edit Account',
          style: TextStyle(color: Colors.white),
        ),
        content: TextField(
          controller: controller,
          style: const TextStyle(color: Colors.white),
          decoration: const InputDecoration(
            labelText: 'Account name',
            labelStyle: TextStyle(color: muted),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              final name = controller.text.trim();
              if (name.isEmpty) return;

              setState(() {
                _accounts[index]['name'] = name;
              });

              Navigator.pop(dialogContext);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  void _deleteAccount(int index) {
    setState(() {
      _accounts.removeAt(index);

      if (_accounts.isEmpty) {
        _activeIndex = -1;
      } else if (_activeIndex == index) {
        _activeIndex = 0;
      } else if (_activeIndex > index) {
        _activeIndex--;
      }
    });
  }

  void _showComingSoon(String feature) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          '$feature will be connected to secure code generation later.',
        ),
      ),
    );
  }

  Widget _accountCard(int index) {
    final account = _accounts[index];
    final active = _activeIndex == index;

    return GestureDetector(
      onTap: () {
        setState(() {
          _activeIndex = index;
        });
      },
      child: Container(
        margin: const EdgeInsets.only(bottom: 13),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: panel,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: active ? Colors.greenAccent : Colors.white12,
            width: active ? 1.5 : 1,
          ),
        ),
        child: Row(
          children: [
            Icon(
              Icons.account_circle,
              color: active ? Colors.greenAccent : blue,
              size: 35,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    account['name']!,
                    style: TextStyle(
                      color: active ? Colors.greenAccent : Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    '${account['service']} account'
                    '${active ? ' • Active' : ''}',
                    style: const TextStyle(
                      color: muted,
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              onPressed: () => _showAccountActions(index),
              icon: const Icon(
                Icons.more_vert,
                color: muted,
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: background,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 12, 15),
              child: Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Accounts',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 26,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: _showAddMenu,
                    icon: const Icon(
                      Icons.add_circle,
                      color: blue,
                      size: 31,
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: _accounts.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(30),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.account_circle_outlined,
                              color: muted,
                              size: 65,
                            ),
                            const SizedBox(height: 15),
                            const Text(
                              'No Accounts Added',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 8),
                            const Text(
                              'Create an account or import a '
                              'configuration to get started.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: muted,
                                fontSize: 12,
                              ),
                            ),
                            const SizedBox(height: 20),
                            ElevatedButton.icon(
                              onPressed: _showAddMenu,
                              icon: const Icon(Icons.add),
                              label: const Text('Add Account'),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: blue,
                                foregroundColor: Colors.white,
                              ),
                            ),
                          ],
                        ),
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                      ),
                      itemCount: _accounts.length,
                      itemBuilder: (context, index) {
                        return _accountCard(index);
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
