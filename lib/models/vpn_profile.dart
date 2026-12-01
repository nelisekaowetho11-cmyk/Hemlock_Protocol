
class VpnProfile {
  final String id;
  String name;
  String protocol;
  String server;
  int port;
  String username;
  String password;
  String uuid;
  String transport;
  String security;
  String sni;
  String alpn;
  String fingerprint;
  String publicKey;
  String shortId;
  String flow;
  String encryption;
  String networkPath;
  String originalLink;
  bool muxEnabled;

  VpnProfile({
    required this.id,
    required this.name,
    required this.protocol,
    required this.server,
    required this.port,
    this.username = '',
    this.password = '',
    this.uuid = '',
    this.transport = 'TCP',
    this.security = 'None',
    this.sni = '',
    this.alpn = '',
    this.fingerprint = '',
    this.publicKey = '',
    this.shortId = '',
    this.flow = '',
    this.encryption = '',
    this.networkPath = '',
    this.originalLink = '',
    this.muxEnabled = false,
  });

  bool get isValid =>
      id.trim().isNotEmpty &&
      server.trim().isNotEmpty &&
      port >= 1 &&
      port <= 65535;

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'protocol': protocol,
      'server': server,
      'port': port,
      'username': username,
      'password': password,
      'uuid': uuid,
      'transport': transport,
      'security': security,
      'sni': sni,
      'alpn': alpn,
      'fingerprint': fingerprint,
      'publicKey': publicKey,
      'shortId': shortId,
      'flow': flow,
      'encryption': encryption,
      'networkPath': networkPath,
      'originalLink': originalLink,
      'muxEnabled': muxEnabled,
    };
  }

  factory VpnProfile.fromJson(Map<String, dynamic> json) {
    final rawPort = json['port'];
    final parsedPort = rawPort is num
        ? rawPort.toInt()
        : int.tryParse(rawPort?.toString() ?? '');

    return VpnProfile(
      id: json['id']?.toString() ?? '',
      name: json['name']?.toString() ?? 'Unnamed Profile',
      protocol: json['protocol']?.toString() ?? 'VLESS',
      server: json['server']?.toString() ?? '',
      port: parsedPort ?? 443,
      username: json['username']?.toString() ?? '',
      password: json['password']?.toString() ?? '',
      uuid: json['uuid']?.toString() ?? '',
      transport: json['transport']?.toString() ?? 'TCP',
      security: json['security']?.toString() ?? 'None',
      sni: json['sni']?.toString() ?? '',
      alpn: json['alpn']?.toString() ?? '',
      fingerprint: json['fingerprint']?.toString() ?? '',
      publicKey: json['publicKey']?.toString() ?? '',
      shortId: json['shortId']?.toString() ?? '',
      flow: json['flow']?.toString() ?? '',
      encryption: json['encryption']?.toString() ?? '',
      networkPath: json['networkPath']?.toString() ?? '',
      originalLink: json['originalLink']?.toString() ?? '',
      muxEnabled: json['muxEnabled'] == true,
    );
  }

  // Converts the PRIME NET ADMIN panel configuration.
  factory VpnProfile.fromPanelConfig(
    Map<String, dynamic> config, {
    String? accountName,
  }) {
    String read(List<String> keys, [String fallback = '']) {
      for (final key in keys) {
        final value = config[key];
        if (value != null && value.toString().trim().isNotEmpty) {
          return value.toString();
        }
      }
      return fallback;
    }

    final protocol = read(['protocol', 'type'], 'VLESS').toUpperCase();
    final secret = read(['secret', 'uuid', 'id', 'password']);

    final rawPort = config['port'];
    final port = rawPort is num
        ? rawPort.toInt()
        : int.tryParse(rawPort?.toString() ?? '') ?? 443;

    final rawMux = config['mux'];
    final mux = rawMux is Map
        ? rawMux['enabled'] == true
        : rawMux == true;

    final rawAlpn = config['alpn'];
    final alpn = rawAlpn is List
        ? rawAlpn.join(',')
        : rawAlpn?.toString() ?? '';

    return VpnProfile(
      id: read(['id'], 'panel-account'),
      name: accountName ?? read(['name', 'account_name'], 'PRIME NET ACCOUNT'),
      protocol: protocol,
      server: read(['server', 'address', 'add']),
      port: port,
      username: read(['username']),
      password: protocol == 'TROJAN' || protocol == 'SHADOWSOCKS'
          ? secret
          : read(['password']),
      uuid: protocol == 'VLESS' || protocol == 'VMESS'
          ? secret
          : read(['uuid']),
      transport: read(['transport', 'network'], 'tcp').toUpperCase(),
      security: read(['security'], 'none').toUpperCase(),
      sni: read(['sni', 'serverName']),
      alpn: alpn,
      fingerprint: read(['fingerprint', 'fp']),
      publicKey: read(['public_key', 'publicKey', 'pbk']),
      shortId: read(['short_id', 'shortId', 'sid']),
      flow: read(['flow']),
      encryption: read(['method', 'encryption']),
      networkPath: read(['path', 'networkPath']),
      muxEnabled: mux,
    );
  }
}
