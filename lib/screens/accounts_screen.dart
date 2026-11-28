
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
  static const Color green = Color(0xFF26D982);

  final List<_PrimeAccount> _accounts = [];
  String? _selectedId;

  void _message(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: panel,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _openAccountForm({_PrimeAccount? account}) async {
    final result = await showModalBottomSheet<_PrimeAccount>(
      context: context,
      isScrollControlled: true,
      backgroundColor: background,
      builder: (context) => SizedBox(
        height: MediaQuery.of(context).size.height * 0.94,
        child: _AccountForm(initial: account),
      ),
    );

    if (result == null || !mounted) return;

    setState(() {
      final index = _accounts.indexWhere(
        (item) => item.id == result.id,
      );

      if (index >= 0) {
        _accounts[index] = result;
      } else {
        _accounts.add(result);
      }

      _selectedId = result.id;
    });

    _message('Account saved in this app session.');
  }

  void _showAddMenu() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: panel,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(22),
        ),
      ),
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'ADD ACCOUNT',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 1.5,
                ),
              ),
              const SizedBox(height: 18),
              _menuItem(
                Icons.person_add_alt_1,
                'CREATE ACCOUNT',
                () {
                  Navigator.pop(context);
                  _openAccountForm();
                },
              ),
              _menuItem(
                Icons.card_giftcard,
                'IMPORT TRIAL',
                () {
                  Navigator.pop(context);
                  _importCode('TRIAL');
                },
              ),
              _menuItem(
                Icons.vpn_key,
                'IMPORT CODE',
                () {
                  Navigator.pop(context);
                  _importCode('CODE');
                },
              ),
              _menuItem(
                Icons.link,
                'V2RAY IMPORT',
                () {
                  Navigator.pop(context);
                  _importV2Ray();
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _menuItem(
    IconData icon,
    String title,
    VoidCallback onTap,
  ) {
    return ListTile(
      leading: Icon(icon, color: blue),
      title: Text(
        title,
        style: const TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w600,
          fontSize: 13,
        ),
      ),
      trailing: const Icon(
        Icons.arrow_forward_ios,
        color: muted,
        size: 15,
      ),
      onTap: onTap,
    );
  }

  Future<void> _importCode(String type) async {
    final controller = TextEditingController();

    final value = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: panel,
        title: Text(
          type == 'TRIAL' ? 'Import Trial' : 'Import Code',
          style: const TextStyle(color: Colors.white),
        ),
        content: TextField(
          controller: controller,
          style: const TextStyle(color: Colors.white),
          decoration: InputDecoration(
            hintText: type == 'TRIAL'
                ? 'Enter PRIME- code'
                : 'Enter PrimeNetVPN:// code',
            hintStyle: const TextStyle(color: muted),
            enabledBorder: const UnderlineInputBorder(
              borderSide: BorderSide(color: blue),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('CANCEL'),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(context, controller.text.trim());
            },
            child: const Text('IMPORT'),
          ),
        ],
      ),
    );

    controller.dispose();

    if (value == null || value.isEmpty || !mounted) return;

    final valid = type == 'TRIAL'
        ? value.toUpperCase().startsWith('PRIME-')
        : value.startsWith('PrimeNetVPN://');

    if (!valid) {
      _message('Invalid $type code format.');
      return;
    }

    _message(
      'Code format accepted. Panel verification is not connected yet.',
    );
  }

  Future<void> _importV2Ray() async {
    final controller = TextEditingController();

    final value = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: panel,
        title: const Text(
          'V2Ray Import',
          style: TextStyle(color: Colors.white),
        ),
        content: TextField(
          controller: controller,
          maxLines: 5,
          style: const TextStyle(color: Colors.white),
          decoration: const InputDecoration(
            hintText: 'Paste VLESS, VMess, Trojan or Shadowsocks link',
            hintStyle: TextStyle(color: muted),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('CANCEL'),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(context, controller.text.trim());
            },
            child: const Text('IMPORT'),
          ),
        ],
      ),
    );

    controller.dispose();

    if (value == null || value.isEmpty || !mounted) return;

    const schemes = [
      'vless://',
      'vmess://',
      'trojan://',
      'ss://',
    ];

    if (!schemes.any(
      (scheme) => value.toLowerCase().startsWith(scheme),
    )) {
      _message('Unsupported V2Ray link format.');
      return;
    }

    _message(
      'Link format recognized. Full import and profile saving '
      'will be connected next.',
    );
  }

  void _selectAccount(_PrimeAccount account) {
    setState(() {
      _selectedId = account.id;
    });

    _message('${account.name} selected.');
  }

  Future<void> _deleteAccount(_PrimeAccount account) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: panel,
        title: const Text(
          'Delete Account?',
          style: TextStyle(color: Colors.white),
        ),
        content: Text(
          'Delete ${account.name} from this session?',
          style: const TextStyle(color: muted),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('CANCEL'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text(
              'DELETE',
              style: TextStyle(color: Colors.redAccent),
            ),
          ),
        ],
      ),
    );

    if (confirm != true || !mounted) return;

    setState(() {
      _accounts.removeWhere((item) => item.id == account.id);

      if (_selectedId == account.id) {
        _selectedId = null;
      }
    });

    _message('Account removed from this session.');
  }

  void _showShareOptions(_PrimeAccount account) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: panel,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(22),
        ),
      ),
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'SHARE ACCOUNT',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 15),
              _menuItem(
                Icons.link,
                'SHARE URL',
                () {
                  Navigator.pop(context);
                  _showShareSetup(account, 'URL');
                },
              ),
              _menuItem(
                Icons.card_giftcard,
                'SHARE TRIAL',
                () {
                  Navigator.pop(context);
                  _showShareSetup(account, 'TRIAL');
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showShareSetup(
    _PrimeAccount account,
    String type,
  ) async {
    final expiry = TextEditingController();
    final deviceId = TextEditingController();
    bool lockConfiguration = false;

    await showDialog<void>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, update) => AlertDialog(
          backgroundColor: panel,
          title: Text(
            'Share ${type == 'URL' ? 'URL' : 'Trial'}',
            style: const TextStyle(color: Colors.white),
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: expiry,
                  style: const TextStyle(color: Colors.white),
                  decoration: const InputDecoration(
                    labelText: 'Optional expiry date and time',
                    hintText: 'YYYY-MM-DD HH:MM',
                    labelStyle: TextStyle(color: muted),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: deviceId,
                  style: const TextStyle(color: Colors.white),
                  decoration: const InputDecoration(
                    labelText: 'Optional Device ID lock',
                    labelStyle: TextStyle(color: muted),
                  ),
                ),
                const SizedBox(height: 10),
                CheckboxListTile(
                  value: lockConfiguration,
                  onChanged: (value) {
                    update(() {
                      lockConfiguration = value ?? false;
                    });
                  },
                  activeColor: blue,
                  contentPadding: EdgeInsets.zero,
                  title: const Text(
                    'Lock configuration',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 13,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'A real share URL or trial code must be issued '
                  'and signed by the PrimeNet panel. The panel '
                  'connection is not configured yet.',
                  style: TextStyle(
                    color: muted,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('CANCEL'),
            ),
            ElevatedButton(
              onPressed: () {
                Navigator.pop(context);
                _message(
                  'Share settings prepared. Connect the panel API '
                  'to generate a real share code.',
                );
              },
              child: const Text('SHARE'),
            ),
          ],
        ),
      ),
    );

    expiry.dispose();
    deviceId.dispose();
  }

  Widget _accountCard(_PrimeAccount account) {
    final selected = _selectedId == account.id;

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: panel,
        borderRadius: BorderRadius.circular(17),
        border: Border.all(
          color: selected ? green : Colors.white12,
          width: selected ? 1.7 : 1,
        ),
      ),
      child: InkWell(
        onTap: () => _selectAccount(account),
        borderRadius: BorderRadius.circular(17),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    account.service == 'SSH'
                        ? Icons.terminal
                        : Icons.language,
                    color: selected ? green : blue,
                    size: 23,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      account.name,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  if (selected)
                    const Icon(
                      Icons.check_circle,
                      color: green,
                    ),
                ],
              ),
              const SizedBox(height: 9),
              Text(
                '${account.service} • ${account.server}:${account.port}',
                style: const TextStyle(
                  color: muted,
                  fontSize: 12,
                ),
              ),
              const SizedBox(height: 5),
              Text(
                account.service == 'SSH'
                    ? account.mode
                    : '${account.protocol} • ${account.transport} • ${account.security}',
                style: const TextStyle(
                  color: muted,
                  fontSize: 11,
                ),
              ),
              const Divider(
                color: Colors.white12,
                height: 24,
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  _actionButton(
                    Icons.share_outlined,
                    'Share',
                    () => _showShareOptions(account),
                    blue,
                  ),
                  _actionButton(
                    Icons.edit_outlined,
                    'Edit',
                    () => _openAccountForm(account: account),
                    Colors.white70,
                  ),
                  _actionButton(
                    Icons.delete_outline,
                    'Delete',
                    () => _deleteAccount(account),
                    Colors.redAccent,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _actionButton(
    IconData icon,
    String label,
    VoidCallback onTap,
    Color color,
  ) {
    return TextButton.icon(
      onPressed: onTap,
      icon: Icon(icon, size: 17, color: color),
      label: Text(
        label,
        style: TextStyle(color: color, fontSize: 12),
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
              padding: const EdgeInsets.fromLTRB(20, 16, 12, 12),
              child: Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Accounts',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 25,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Add account',
                    onPressed: _showAddMenu,
                    icon: const Icon(
                      Icons.add_circle,
                      color: blue,
                      size: 34,
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  '${_accounts.length} saved accounts',
                  style: const TextStyle(
                    color: muted,
                    fontSize: 12,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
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
                              color: blue,
                              size: 70,
                            ),
                            const SizedBox(height: 18),
                            const Text(
                              'No Accounts Yet',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 19,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 9),
                            const Text(
                              'Create an account or import a trial, '
                              'sharing code or V2Ray configuration.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: muted,
                                height: 1.5,
                                fontSize: 13,
                              ),
                            ),
                            const SizedBox(height: 22),
                            ElevatedButton.icon(
                              onPressed: _showAddMenu,
                              icon: const Icon(Icons.add),
                              label: const Text('ADD ACCOUNT'),
                            ),
                          ],
                        ),
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(18, 5, 18, 20),
                      itemCount: _accounts.length,
                      itemBuilder: (context, index) {
                        return _accountCard(_accounts[index]);
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PrimeAccount {
  final String id;
  final String name;
  final String service;
  final String mode;
  final String server;
  final String port;
  final String protocol;
  final String transport;
  final String security;
  final Map<String, String> fields;

  const _PrimeAccount({
    required this.id,
    required this.name,
    required this.service,
    required this.mode,
    required this.server,
    required this.port,
    required this.protocol,
    required this.transport,
    required this.security,
    required this.fields,
  });
}

class _AccountForm extends StatefulWidget {
  final _PrimeAccount? initial;

  const _AccountForm({this.initial});

  @override
  State<_AccountForm> createState() => _AccountFormState();
}

class _AccountFormState extends State<_AccountForm> {
  static const Color panel = Color(0xFF101F36);
  static const Color blue = Color(0xFF168CFF);
  static const Color muted = Color(0xFF8FA5C2);

  final _formKey = GlobalKey<FormState>();
  final Map<String, TextEditingController> _controllers = {};

  String _service = 'SSH';
  String _mode = 'DIRECT CONNECTION';
  String _protocol = 'VLESS';
  String _transport = 'TCP';
  String _security = 'NONE';

  final List<String> _modes = [
    'DIRECT CONNECTION',
    'SSL PAYLOAD + PROXY',
    'HTTP PAYLOAD + PROXY',
  ];

  final List<String> _protocols = [
    'VLESS',
    'TROJAN',
    'VMESS',
    'SHADOWSOCKS',
  ];

  final List<String> _transports = [
    'TCP',
    'gRPC',
    'WebSocket',
    'HTTP Upgrade',
  ];

  final List<String> _securities = [
    'NONE',
    'TLS',
    'REALITY',
  ];

  @override
  void initState() {
    super.initState();

    final account = widget.initial;

    if (account != null) {
      _service = account.service;
      _mode = account.mode;
      _protocol = account.protocol;
      _transport = account.transport;
      _security = account.security;

      for (final entry in account.fields.entries) {
        _controllers[entry.key] =
            TextEditingController(text: entry.value);
      }

      _controllers['name'] =
          TextEditingController(text: account.name);
      _controllers['server'] =
          TextEditingController(text: account.server);
      _controllers['port'] =
          TextEditingController(text: account.port);
    }
  }

  TextEditingController _controller(String key) {
    return _controllers.putIfAbsent(
      key,
      () => TextEditingController(),
    );
  }

  @override
  void dispose() {
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  Widget _field(
    String key,
    String label, {
    bool secret = false,
    bool required = false,
    TextInputType keyboard = TextInputType.text,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: TextFormField(
        controller: _controller(key),
        obscureText: secret,
        keyboardType: keyboard,
        style: const TextStyle(color: Colors.white),
        validator: (value) {
          if (required && (value == null || value.trim().isEmpty)) {
            return '$label is required';
          }
          return null;
        },
        decoration: InputDecoration(
          labelText: label,
          labelStyle: const TextStyle(color: muted),
          filled: true,
          fillColor: const Color(0xFF0B192D),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide.none,
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: blue),
          ),
        ),
      ),
    );
  }

  Widget _dropdown(
    String label,
    String value,
    List<String> options,
    ValueChanged<String?> onChanged,
  ) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: DropdownButtonFormField<String>(
        value: value,
        dropdownColor: panel,
        isExpanded: true,
        style: const TextStyle(color: Colors.white),
        decoration: InputDecoration(
          labelText: label,
          labelStyle: const TextStyle(color: muted),
          filled: true,
          fillColor: const Color(0xFF0B192D),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide.none,
          ),
        ),
        items: options.map((item) {
          return DropdownMenuItem(
            value: item,
            child: Text(item),
          );
        }).toList(),
        onChanged: onChanged,
      ),
    );
  }

  void _save() {
    if (!_formKey.currentState!.validate()) return;

    final port = _controller('port').text.trim();
    final portNumber = int.tryParse(port);

    if (portNumber == null || portNumber < 1 || portNumber > 65535) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter a valid port number.')),
      );
      return;
    }

    final name = _controller('name').text.trim();
    final server = _controller('server').text.trim();

    final fields = <String, String>{};

    for (final entry in _controllers.entries) {
      if (entry.key != 'name' &&
          entry.key != 'server' &&
          entry.key != 'port') {
        fields[entry.key] = entry.value.text.trim();
      }
    }

    final account = _PrimeAccount(
      id: widget.initial?.id ??
          DateTime.now().microsecondsSinceEpoch.toString(),
      name: name,
      service: _service,
      mode: _mode,
      server: server,
      port: port,
      protocol: _protocol,
      transport: _transport,
      security: _security,
      fields: fields,
    );

    Navigator.pop(context, account);
  }

  Widget _sectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.only(top: 12, bottom: 12),
      child: Text(
        title,
        style: const TextStyle(
          color: blue,
          fontSize: 12,
          fontWeight: FontWeight.bold,
          letterSpacing: 1.3,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isSsh = _service == 'SSH';

    return Scaffold(
      backgroundColor: const Color(0xFF071224),
      appBar: AppBar(
        backgroundColor: const Color(0xFF071224),
        foregroundColor: Colors.white,
        title: Text(
          widget.initial == null ? 'Create Account' : 'Edit Account',
        ),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 25),
          children: [
            _sectionTitle('SERVICE'),
            _dropdown(
              'Service',
              _service,
              const ['SSH', 'XRAY'],
              (value) {
                if (value != null) {
                  setState(() {
                    _service = value;
                  });
                }
              },
            ),

            if (isSsh) ...[
              _sectionTitle('ACCOUNT DETAILS'),
              _field('name', 'Account Name', required: true),
              _field('server', 'SSH Host / IP', required: true),
              _field(
                'port',
                'SSH Port',
                required: true,
                keyboard: TextInputType.number,
              ),
              _field('username', 'SSH Username', required: true),
              _field(
                'password',
                'SSH Password',
                secret: true,
                required: true,
              ),
              _sectionTitle('CONNECTION MODE'),
              _dropdown(
                'Connection Mode',
                _mode,
                _modes,
                (value) {
                  if (value != null) {
                    setState(() => _mode = value);
                  }
                },
              ),
            ],

            if (!isSsh) ...[
              _sectionTitle('XRAY ACCOUNT DETAILS'),
              _field('name', 'Account Name', required: true),
              _field('server', 'Server Address', required: true),
              _field(
                'port',
                'Server Port',
                required: true,
                keyboard: TextInputType.number,
              ),
              _dropdown(
                'Protocol',
                _protocol,
                _protocols,
                (value) {
                  if (value != null) {
                    setState(() => _protocol = value);
                  }
                },
              ),

              if (_protocol == 'VLESS' || _protocol == 'VMESS')
                _field('uuid', 'UUID', required: true),

              if (_protocol == 'TROJAN')
                _field(
                  'password',
                  'Trojan Password',
                  secret: true,
                  required: true,
                ),

              if (_protocol == 'SHADOWSOCKS') ...[
                _field('method', 'Encryption Method', required: true),
                _field(
                  'password',
                  'Shadowsocks Password',
                  secret: true,
                  required: true,
                ),
              ],

              _sectionTitle('CONNECTION MODE'),
              _dropdown(
                'Connection Mode',
                _mode,
                _modes,
                (value) {
                  if (value != null) {
                    setState(() => _mode = value);
                  }
                },
              ),

              _sectionTitle('TRANSPORT'),
              _dropdown(
                'Transport',
                _transport,
                _transports,
                (value) {
                  if (value != null) {
                    setState(() => _transport = value);
                  }
                },
              ),

              if (_transport != 'TCP')
                _field(
                  'path',
                  _transport == 'gRPC'
                      ? 'gRPC Service Name'
                      : 'Transport Path',
                ),

              if (_transport == 'WebSocket' ||
                  _transport == 'HTTP Upgrade')
                _field('host', 'Transport Host'),

              _sectionTitle('SECURITY'),
              _dropdown(
                'Security',
                _security,
                _securities,
                (value) {
                  if (value != null) {
                    setState(() => _security = value);
                  }
                },
              ),

              if (_security == 'TLS') ...[
                _field('sni', 'SNI / Server Name'),
                _field('alpn', 'ALPN'),
                _field('fingerprint', 'Fingerprint'),
              ],

              if (_security == 'REALITY') ...[
                _field('sni', 'Reality Server Name'),
                _field('publicKey', 'Reality Public Key'),
                _field('shortId', 'Reality Short ID'),
                _field('fingerprint', 'Fingerprint'),
                _field('flow', 'Flow'),
              ],
            ],

            if (_mode == 'SSL PAYLOAD + PROXY' ||
                _mode == 'HTTP PAYLOAD + PROXY') ...[
              _sectionTitle('PROXY SETTINGS'),
              _field('proxyHost', 'Proxy Host', required: true),
              _field(
                'proxyPort',
                'Proxy Port',
                keyboard: TextInputType.number,
                required: true,
              ),
              _field(
                'payload',
                'Payload',
                required: true,
              ),
              if (_mode == 'SSL PAYLOAD + PROXY')
                _field('sslHost', 'SSL Host / SNI'),
            ],

            const SizedBox(height: 15),

            SizedBox(
              height: 53,
              child: ElevatedButton.icon(
                onPressed: _save,
                icon: const Icon(Icons.save),
                label: const Text(
                  'SAVE ACCOUNT',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    letterSpacing: 1,
                  ),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: blue,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
