
import 'package:flutter/material.dart';

import '../models/vpn_profile.dart';
import '../services/profile_store.dart';
import 'create_screen.dart';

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

  final ProfileStore _profileStore = ProfileStore();

  List<VpnProfile> _accounts = [];
  String? _activeId;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadProfiles();
  }

  Future<void> _loadProfiles() async {
    try {
      final profiles = await _profileStore.loadProfiles();

      if (!mounted) return;

      setState(() {
        _accounts = profiles;
        _loading = false;
        if (_activeId != null &&
            !_accounts.any((item) => item.id == _activeId)) {
          _activeId = null;
        }
      });
    } catch (error) {
      if (!mounted) return;

      setState(() => _loading = false);
      _message('Could not load accounts: $error');
    }
  }

  void _message(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  Future<void> _showAddMenu() async {
    final option = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: panel,
      builder: (sheetContext) {
        const options = [
          'Create Account',
          'Import Trial',
          'Import Code',
          'V2RAY Import',
        ];

        const icons = [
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
                    onTap: () => Navigator.pop(
                      sheetContext,
                      options[i],
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );

    if (!mounted || option == null) return;

    if (option == 'Create Account') {
      await _openCreateScreen();
    } else {
      _openImportDialog(option);
    }
  }

  Future<void> _openCreateScreen() async {
    final profile = await Navigator.of(context).push<VpnProfile>(
      MaterialPageRoute(
        builder: (_) => const PrimeNetCreateScreen(),
      ),
    );

    if (!mounted || profile == null) return;

    try {
      await _profileStore.saveProfile(profile);
      await _loadProfiles();

      if (!mounted) return;

      setState(() => _activeId = profile.id);
      _message('Account saved successfully.');
    } catch (error) {
      _message('Could not save account: $error');
    }
  }

  void _openImportDialog(String option) {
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
          maxLines: 4,
          style: const TextStyle(color: Colors.white),
          decoration: InputDecoration(
            hintText: option == 'Import Trial'
                ? 'Enter PRIME- code'
                : option == 'Import Code'
                    ? 'Paste PrimeNetVPN:// code'
                    : 'Paste V2Ray account link',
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
              _message(
                '$option import will be connected to the parser next.',
              );
            },
            child: const Text('Continue'),
          ),
        ],
      ),
    );
  }

  void _showAccountActions(VpnProfile account) {
    showModalBottomSheet(
      context: context,
      backgroundColor: panel,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: Text(
                account.name,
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
                _showShareOptions(account);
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
                _showEditDialog(account);
              },
            ),
            ListTile(
              leading: const Icon(
                Icons.delete_outline,
                color: Colors.red,
              ),
              title: const Text(
                'Delete',
                style: TextStyle(color: Colors.white),
              ),
              onTap: () {
                Navigator.pop(sheetContext);
                _deleteAccount(account);
              },
            ),
          ],
        ),
      ),
    );
  }

  void _showShareOptions(VpnProfile account) {
    showModalBottomSheet(
      context: context,
      backgroundColor: panel,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: Text(
                'Share ${account.name}',
                style: const TextStyle(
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
                _message('PrimeNet sharing will be connected next.');
              },
            ),
            ListTile(
              leading: const Icon(
                Icons.card_giftcard,
                color: blue,
              ),
              title: const Text(
                'Share TRIAL',
                style: TextStyle(color: Colors.white),
              ),
              onTap: () {
                Navigator.pop(sheetContext);
                _message('Trial Code generation will be connected next.');
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showEditDialog(VpnProfile account) async {
    final controller = TextEditingController(text: account.name);

    final result = await showDialog<String>(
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
              Navigator.pop(
                dialogContext,
                controller.text.trim(),
              );
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );

    controller.dispose();

    if (!mounted || result == null || result.isEmpty) return;

    try {
      account.name = result;
      await _profileStore.saveProfile(account);
      await _loadProfiles();
      if (mounted) _message('Account updated.');
    } catch (error) {
      _message('Could not update account: $error');
    }
  }

  Future<void> _deleteAccount(VpnProfile account) async {
    try {
      await _profileStore.deleteProfile(account.id);

      if (!mounted) return;

      setState(() {
        _accounts.removeWhere((item) => item.id == account.id);
        if (_activeId == account.id) {
          _activeId = null;
        }
      });

      _message('Account deleted.');
    } catch (error) {
      _message('Could not delete account: $error');
    }
  }

  Widget _accountCard(VpnProfile account) {
    final active = _activeId == account.id;

    return GestureDetector(
      onTap: () {
        setState(() => _activeId = account.id);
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
                    account.name,
                    style: TextStyle(
                      color: active ? Colors.greenAccent : Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    '${account.protocol} • ${account.server}:${account.port}',
                    style: const TextStyle(
                      color: muted,
                      fontSize: 11,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${account.transport} • ${account.security}'
                    '${active ? ' • Selected' : ''}',
                    style: const TextStyle(
                      color: muted,
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              onPressed: () => _showAccountActions(account),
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
              child: _loading
                  ? const Center(
                      child: CircularProgressIndicator(
                        color: blue,
                      ),
                    )
                  : _accounts.isEmpty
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
                      : RefreshIndicator(
                          onRefresh: _loadProfiles,
                          child: ListView.builder(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 18,
                            ),
                            itemCount: _accounts.length,
                            itemBuilder: (context, index) {
                              return _accountCard(_accounts[index]);
                            },
                          ),
                        ),
            ),
          ],
        ),
      ),
    );
  }
}
