
import 'dart:convert';

import '../models/vpn_profile.dart';

class ProfileLinkParser {
  static VpnProfile parse(String input) {
    final link = input.trim();

    if (link.isEmpty) {
      throw const FormatException('Account link is empty.');
    }

    if (link.startsWith('vmess://')) {
      return _parseVmess(link);
    }

    if (link.startsWith('vless://')) {
      return _parseUri(link, 'VLESS');
    }

    if (link.startsWith('trojan://')) {
      return _parseUri(link, 'Trojan');
    }

    if (link.startsWith('ss://')) {
      return _parseShadowsocks(link);
    }

    throw const FormatException(
      'Unsupported link. Supported formats: '
      'VLESS, VMess, Trojan and Shadowsocks.',
    );
  }

  static VpnProfile _parseUri(String link, String protocol) {
    final uri = Uri.parse(link);

    final server = uri.host;
    final port = uri.port;
    final credential = uri.userInfo;

    if (server.isEmpty || port < 1 || port > 65535) {
      throw const FormatException(
        'Invalid server address or port.',
      );
    }

    if (credential.isEmpty) {
      throw FormatException(
        '$protocol account is missing its credentials.',
      );
    }

    final query = uri.queryParameters;

    return VpnProfile(
      id: _newId(),
      name: uri.fragment.isNotEmpty
          ? uri.fragment
          : '$protocol Profile',
      protocol: protocol,
      server: server,
      port: port,
      uuid: protocol == 'VLESS' ? credential : '',
      password: protocol == 'Trojan' ? credential : '',
      transport: _transport(
        query['type'] ?? query['network'] ?? 'tcp',
      ),
      security: _security(query['security'] ?? 'none'),
      sni: query['sni'] ?? query['host'] ?? '',
      alpn: query['alpn'] ?? '',
      fingerprint: query['fp'] ?? '',
      publicKey: query['pbk'] ?? query['publicKey'] ?? '',
      shortId: query['sid'] ?? query['shortId'] ?? '',
      flow: query['flow'] ?? '',
      encryption: query['encryption'] ?? '',
      networkPath: query['path'] ?? query['serviceName'] ?? '',
      originalLink: link,
    );
  }

  static VpnProfile _parseVmess(String link) {
    final encoded = link.substring('vmess://'.length);
    final decoded = _decodeBase64(
      Uri.decodeComponent(encoded),
    );

    final dynamic data = jsonDecode(decoded);

    if (data is! Map) {
      throw const FormatException(
        'Invalid VMess account data.',
      );
    }

    final server = data['add']?.toString() ?? '';
    final port = int.tryParse(data['port']?.toString() ?? '') ?? 0;
    final uuid = data['id']?.toString() ?? '';

    if (server.isEmpty ||
        port < 1 ||
        port > 65535 ||
        uuid.isEmpty) {
      throw const FormatException(
        'VMess account is missing required fields.',
      );
    }

    final name = data['ps']?.toString().trim() ?? '';

    return VpnProfile(
      id: _newId(),
      name: name.isEmpty ? 'VMess Profile' : name,
      protocol: 'VMess',
      server: server,
      port: port,
      uuid: uuid,
      transport: _transport(data['net']?.toString() ?? 'tcp'),
      security: _security(data['tls']?.toString() ?? 'none'),
      sni: data['sni']?.toString() ??
          data['host']?.toString() ??
          '',
      alpn: data['alpn']?.toString() ?? '',
      fingerprint: data['fp']?.toString() ?? '',
      networkPath: data['path']?.toString() ?? '',
      encryption: data['scy']?.toString() ?? 'auto',
      originalLink: link,
    );
  }

  static VpnProfile _parseShadowsocks(String link) {
    final withoutScheme = link.substring('ss://'.length);
    final withoutFragment = withoutScheme.split('#').first;
    final withoutQuery = withoutFragment.split('?').first;

    String credentials;
    String serverAddress;

    if (withoutQuery.contains('@')) {
      final at = withoutQuery.lastIndexOf('@');

      credentials = withoutQuery.substring(0, at);
      serverAddress = withoutQuery.substring(at + 1);

      try {
        credentials = Uri.decodeComponent(credentials);
      } catch (_) {
        throw const FormatException(
          'Invalid Shadowsocks credentials.',
        );
      }

      if (!credentials.contains(':')) {
        credentials = _decodeBase64(credentials);
      }
    } else {
      final decoded = _decodeBase64(withoutQuery);
      final at = decoded.lastIndexOf('@');

      if (at < 0) {
        throw const FormatException(
          'Invalid Shadowsocks link.',
        );
      }

      credentials = decoded.substring(0, at);
      serverAddress = decoded.substring(at + 1);
    }

    final separator = credentials.indexOf(':');

    if (separator < 1 || separator == credentials.length - 1) {
      throw const FormatException(
        'Invalid Shadowsocks credentials.',
      );
    }

    final method = credentials.substring(0, separator);
    final password = credentials.substring(separator + 1);

    final serverUri = Uri.parse('ss://$serverAddress');
    final server = serverUri.host;
    final port = serverUri.port;

    if (server.isEmpty || port < 1 || port > 65535) {
      throw const FormatException(
        'Invalid Shadowsocks server address or port.',
      );
    }

    final name = withoutFragmentName(link);

    return VpnProfile(
      id: _newId(),
      name: name.isEmpty ? 'Shadowsocks Profile' : name,
      protocol: 'Shadowsocks',
      server: server,
      port: port,
      password: password,
      encryption: method,
      originalLink: link,
    );
  }

  static String withoutFragmentName(String link) {
    final index = link.indexOf('#');

    if (index < 0 || index == link.length - 1) {
      return '';
    }

    try {
      return Uri.decodeComponent(link.substring(index + 1));
    } catch (_) {
      return '';
    }
  }

  static String _decodeBase64(String value) {
    var normalized = value
        .replaceAll('-', '+')
        .replaceAll('_', '/')
        .replaceAll(RegExp(r'\s'), '');

    while (normalized.length % 4 != 0) {
      normalized += '=';
    }

    try {
      return utf8.decode(
        base64.decode(normalized),
        allowMalformed: false,
      );
    } catch (_) {
      throw const FormatException(
        'Invalid Base64 account data.',
      );
    }
  }

  static String _newId() {
    return DateTime.now().microsecondsSinceEpoch.toString();
  }

  static String _transport(String value) {
    switch (value.toLowerCase()) {
      case 'ws':
      case 'websocket':
        return 'WebSocket';
      case 'grpc':
        return 'gRPC';
      case 'httpupgrade':
        return 'HTTPUpgrade';
      case 'xhttp':
        return 'XHTTP';
      default:
        return 'TCP';
    }
  }

  static String _security(String value) {
    switch (value.toLowerCase()) {
      case 'tls':
        return 'TLS';
      case 'reality':
        return 'REALITY';
      default:
        return 'None';
    }
  }
}
