import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:fluffychat/config/setting_keys.dart';
import 'package:fluffychat/utils/platform_infos.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:matrix/matrix.dart';
import 'package:package_info_plus/package_info_plus.dart';

import 'mcp_http_server.dart';
import 'mcp_protocol.dart';
import 'messenger_tools.dart';

enum McpServerStatus { off, waitingForLogin, running, error }

/// Der Port ist schon belegt (läuft die App zweimal?). Den Text dazu setzt
/// die Einstellungsseite in der Sprache der App.
class McpPortInUse {
  final int port;

  const McpPortInUse(this.port);

  @override
  bool operator ==(Object other) => other is McpPortInUse && other.port == port;

  @override
  int get hashCode => port.hashCode;

  @override
  String toString() => 'Port $port in use';
}

/// Schaltet den lokalen MCP-Server für Claude Code ein und aus und verwaltet
/// den Token. Eine Instanz für die ganze App, weil es nur einen Port gibt;
/// [MatrixState] meldet den Client an, die Einstellungsseite den Schalter.
///
/// Nur auf dem Desktop: auf dem Handy läuft kein Claude Code daneben.
class McpController extends ChangeNotifier {
  static final instance = McpController._();

  McpController._();

  static const port = McpHttpServer.defaultPort;
  static const _enabledKey = 'com.deltastone.mcp.enabled';
  static const _tokenKey = 'com.deltastone.mcp.token';

  bool get isSupported => PlatformInfos.isDesktop;

  McpServerStatus _status = McpServerStatus.off;
  McpServerStatus get status => _status;

  /// Warum der Server nicht läuft: [McpPortInUse] oder der Text der
  /// Ausnahme.
  Object? _error;
  Object? get error => _error;

  Client Function()? _client;
  McpHttpServer? _server;
  String? _token;
  Future<void> _pending = Future.value();
  StreamSubscription<LoginState>? _loginSub;
  Timer? _retryTimer;

  bool get enabled =>
      isSupported && (AppSettings.store.getBool(_enabledKey) ?? false);

  /// Von [MatrixState.initState]: ab jetzt gibt es Clients.
  Future<void> attach(Client Function() client) {
    _client = client;
    return sync();
  }

  /// Von [MatrixState.dispose].
  Future<void> detach() {
    _client = null;
    _retryTimer?.cancel();
    _retryTimer = null;
    _loginSub?.cancel();
    _loginSub = null;
    return _serialized(_stop);
  }

  Future<void> setEnabled(bool enabled) async {
    await AppSettings.store.setBool(_enabledKey, enabled);
    await sync();
  }

  /// Der aktive Client, wenn er angemeldet ist. Der Getter in MatrixState
  /// wirft, solange es gar keinen Client gibt.
  Client? get _loggedInClient {
    try {
      final client = _client?.call();
      return client != null && client.isLogged() ? client : null;
    } catch (_) {
      return null;
    }
  }

  /// Startet oder stoppt den Server passend zu Schalter und Anmeldung. Auch
  /// von der Einstellungsseite, falls man sich erst nach dem Start anmeldet.
  Future<void> sync() => _serialized(() async {
    if (!isSupported) return;
    if (!enabled) {
      await _stop();
      return;
    }
    if (_loggedInClient == null) {
      await _stop();
      _setStatus(McpServerStatus.waitingForLogin);
      _waitForLogin();
      return;
    }
    if (_server != null) return;
    await _start();
  });

  /// Beim App-Start kann der Client noch beim Anmelden sein: dann startet
  /// der Server, sobald er angemeldet ist.
  void _waitForLogin() {
    _loginSub?.cancel();
    _loginSub = null;
    Client? client;
    try {
      client = _client?.call();
    } catch (_) {
      client = null;
    }
    // Messenger: Gleich nach dem App-Start gibt es oft noch keinen Client
    // (der Getter wirft); ohne neuen Versuch startete der Server dann nie.
    if (client == null) {
      if (_client != null) {
        _retryTimer?.cancel();
        _retryTimer = Timer(const Duration(seconds: 2), sync);
      }
      return;
    }
    _loginSub = client.onLoginStateChanged.stream
        .where((state) => state == LoginState.loggedIn)
        .take(1)
        .listen((_) => sync());
  }

  Future<void> _start() async {
    final token = await this.token();
    final server = McpHttpServer(
      McpEndpoint(
        backend: MessengerTools(() => _loggedInClient),
        token: () => _token ?? token,
        serverVersion: await _version(),
      ),
    );
    try {
      await server.start(port: port);
      _server = server;
      _setStatus(McpServerStatus.running);
      Logs().i('[MCP] Server läuft auf 127.0.0.1:$port');
    } on SocketException catch (e) {
      Logs().w('[MCP] Port $port nicht frei', e);
      _setStatus(McpServerStatus.error, const McpPortInUse(port));
    } catch (e, s) {
      Logs().w('[MCP] Server startet nicht', e, s);
      _setStatus(McpServerStatus.error, e.toString());
    }
  }

  Future<void> _stop() async {
    final server = _server;
    _server = null;
    await server?.stop();
    _setStatus(McpServerStatus.off);
  }

  /// Der Token, beim ersten Mal erzeugt.
  Future<String> token() async {
    final cached = _token;
    if (cached != null) return cached;
    final stored = await _readToken();
    if (stored != null && stored.isNotEmpty) return _token = stored;
    return regenerateToken();
  }

  /// Neuer Token; der alte gilt ab sofort nicht mehr, auch im laufenden
  /// Server (der fragt bei jeder Anfrage nach [_token]).
  Future<String> regenerateToken() async {
    final random = Random.secure();
    final bytes = List<int>.generate(32, (_) => random.nextInt(256));
    final token = base64UrlEncode(bytes).replaceAll('=', '');
    _token = token;
    await _writeToken(token);
    notifyListeners();
    return token;
  }

  /// Der Befehl für das Terminal, mit dem echten Token.
  Future<String> command() async =>
      'claude mcp add --transport http --scope user messenger '
      'http://127.0.0.1:$port/mcp '
      '--header "Authorization: Bearer ${await token()}"';

  // Der Token liegt im Schlüsselbund (wie der Datenbank-Schlüssel der App);
  // wo der nicht geht (Linux ohne libsecret), in den Einstellungen.
  static const _secureStorage = FlutterSecureStorage();

  static Future<String?> _readToken() async {
    try {
      final token = await _secureStorage.read(key: _tokenKey);
      if (token != null) return token;
    } catch (e) {
      Logs().w('[MCP] Schlüsselbund nicht lesbar', e);
    }
    return AppSettings.store.getString(_tokenKey);
  }

  static Future<void> _writeToken(String token) async {
    try {
      await _secureStorage.write(key: _tokenKey, value: token);
      await AppSettings.store.remove(_tokenKey);
    } catch (e) {
      Logs().w('[MCP] Schlüsselbund nicht beschreibbar', e);
      await AppSettings.store.setString(_tokenKey, token);
    }
  }

  static Future<String> _version() async {
    try {
      return (await PackageInfo.fromPlatform()).version;
    } catch (_) {
      return '0.0.0';
    }
  }

  void _setStatus(McpServerStatus status, [Object? error]) {
    if (_status == status && _error == error) return;
    _status = status;
    _error = error;
    notifyListeners();
  }

  /// Ein Start oder Stopp nach dem anderen, sonst bindet ein schneller
  /// Doppelklick den Port zweimal.
  Future<void> _serialized(Future<void> Function() action) {
    final next = _pending.then((_) => action()).catchError((Object e) {
      Logs().w('[MCP] Fehler beim Umschalten', e);
    });
    _pending = next;
    return next;
  }
}
