import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

/// Client für die Provisioning-API der bridgev2-Bridges
/// (`/_matrix/provision/v3/…`, mautrix-go `bridgev2/matrix/provisioning.go`).
///
/// Die App meldet sich mit ihrem eigenen Matrix-Zugangstoken an
/// (`provisioning.allow_matrix_auth: true` in der Bridge-Config); die Bridge
/// prüft ihn per `whoami` beim Homeserver und verlangt dazu die Matrix-ID im
/// Parameter `user_id`. Das shared secret der Bridges kennt die App nicht.
///
/// Von außen erreicht die App jede Bridge unter
/// `https://<homeserver>/_matrix/provision/<slug>/v3/…`: Pangolin gibt den
/// Pfad `/_matrix/provision` an den kleinen Proxy `bridge-provision` auf dem
/// Pi, der je `<slug>` an die Bridge weiterreicht (siehe Home Server Stack).
class BridgeProvisioning {
  final Uri homeserver;
  final String slug;
  final String userId;

  /// Liefert den aktuellen Zugangstoken; Synapse erneuert ihn alle paar
  /// Minuten, ein Login-Dialog bleibt länger offen.
  final String Function() accessToken;
  final http.Client _http;

  BridgeProvisioning({
    required this.homeserver,
    required this.slug,
    required this.userId,
    required this.accessToken,
    http.Client? httpClient,
  }) : _http = httpClient ?? http.Client();

  Uri _uri(String path) => homeserver.replace(
    path: '/_matrix/provision/$slug/v3/$path',
    queryParameters: {'user_id': userId},
  );

  Future<Map<String, Object?>> _request(
    String method,
    String path, {
    Map<String, Object?>? body,
    Duration timeout = const Duration(seconds: 30),
  }) async {
    final request = http.Request(method, _uri(path))
      ..headers['Authorization'] = 'Bearer ${accessToken()}';
    if (body != null) {
      request.headers['Content-Type'] = 'application/json';
      request.body = jsonEncode(body);
    }
    final response = await http.Response.fromStream(
      await _http.send(request).timeout(timeout),
    ).timeout(timeout);
    Object? json;
    try {
      json = jsonDecode(utf8.decode(response.bodyBytes));
    } on FormatException {
      json = null;
    }
    final map = json is Map ? json.cast<String, Object?>() : null;
    if (response.statusCode >= 200 && response.statusCode < 300) {
      return map ?? const {};
    }
    throw ProvisioningException.fromResponse(response.statusCode, map);
  }

  /// Name des Netzes, Anmeldewege und alle Konten des Nutzers mit Zustand.
  Future<ProvisioningWhoami> whoami() async =>
      ProvisioningWhoami.fromJson(await _request('GET', 'whoami'));

  /// Beginnt eine Anmeldung auf dem Weg [flowId] (aus [whoami]).
  Future<BridgeLoginStep> startLogin(String flowId) async =>
      BridgeLoginStep.fromJson(
        await _request('POST', 'login/start/${Uri.encodeComponent(flowId)}'),
      );

  /// Schickt die Eingaben eines `user_input`- oder `cookies`-Schritts.
  Future<BridgeLoginStep> submitStep(
    BridgeLoginStep step,
    Map<String, String> values,
  ) async => BridgeLoginStep.fromJson(
    await _request(
      'POST',
      'login/step/${step.loginId}/${Uri.encodeComponent(step.stepId)}/'
          '${step.type.wire}',
      body: values,
    ),
  );

  /// Wartet bei einem `display_and_wait`-Schritt, bis auf der anderen Seite
  /// etwas passiert (QR-Code gescannt, neuer QR-Code, Anmeldung im Browser
  /// fertig). Die Bridge hält die Anfrage so lange offen.
  Future<BridgeLoginStep> waitStep(
    BridgeLoginStep step, {
    Duration timeout = const Duration(minutes: 30),
  }) async => BridgeLoginStep.fromJson(
    await _request(
      'POST',
      'login/step/${step.loginId}/${Uri.encodeComponent(step.stepId)}/'
          'display_and_wait',
      timeout: timeout,
    ),
  );

  /// Bricht eine Anmeldung ab. Erst neuere bridgev2-Versionen kennen das;
  /// ältere lassen sie nach einer Weile selbst verfallen. Fehler zählen nicht.
  Future<void> cancelLogin(String loginId) async {
    try {
      await _request(
        'POST',
        'login/cancel/$loginId',
        timeout: const Duration(seconds: 10),
      );
    } catch (_) {}
  }

  /// Meldet das Konto [loginId] in der Bridge ab (wie `logout <id>` im
  /// Bot-Chat). Die Chats bleiben stehen.
  Future<void> logout(String loginId) async =>
      _request('POST', 'logout/${Uri.encodeComponent(loginId)}');

  void close() => _http.close();
}

/// Ein Fehler der Provisioning-API.
class ProvisioningException implements Exception {
  final int statusCode;
  final String? errcode;
  final String? error;

  const ProvisioningException(this.statusCode, {this.errcode, this.error});

  factory ProvisioningException.fromResponse(
    int statusCode,
    Map<String, Object?>? json,
  ) => ProvisioningException(
    statusCode,
    errcode: json?['errcode'] as String?,
    error: json?['error'] as String?,
  );

  /// Die API ist von hier aus nicht erreichbar: Den Pfad kennt nur Synapse
  /// (`M_UNRECOGNIZED`), Pangolin hat keine Freigabe (404 ohne JSON) oder der
  /// Proxy erreicht die Bridge nicht (502/503/504).
  bool get unavailable =>
      errcode == 'M_UNRECOGNIZED' ||
      (statusCode == 404 && errcode == null) ||
      statusCode == 502 ||
      statusCode == 503 ||
      statusCode == 504;

  @override
  String toString() {
    if (unavailable) return 'Bridge von hier aus nicht erreichbar';
    if (errcode == 'M_UNKNOWN_TOKEN' || errcode == 'M_MISSING_TOKEN') {
      return 'Bridge hat die Anmeldung der App abgelehnt';
    }
    if (errcode == 'M_FORBIDDEN') return 'Keine Berechtigung bei der Bridge';
    return error ?? 'Fehler $statusCode${errcode == null ? '' : ' ($errcode)'}';
  }
}

/// Ein Anmeldeweg einer Bridge.
class BridgeLoginFlow {
  final String id;
  final String name;
  final String description;

  const BridgeLoginFlow({
    required this.id,
    required this.name,
    this.description = '',
  });

  factory BridgeLoginFlow.fromJson(Map<String, Object?> json) =>
      BridgeLoginFlow(
        id: json['id'] as String? ?? '',
        name: json['name'] as String? ?? '',
        description: json['description'] as String? ?? '',
      );
}

/// Ein Konto in einer bridgev2-Bridge, wie `whoami` es liefert.
class ProvisioningLogin {
  final String id;
  final String name;
  final String? phone;
  final String? email;
  final String? username;

  /// bridgev2-Zustand (`CONNECTED`, `BAD_CREDENTIALS` …), leer, wenn keiner.
  final String state;
  final String? error;
  final String? message;
  final DateTime? stateAt;

  const ProvisioningLogin({
    required this.id,
    required this.name,
    this.phone,
    this.email,
    this.username,
    this.state = '',
    this.error,
    this.message,
    this.stateAt,
  });

  factory ProvisioningLogin.fromJson(Map<String, Object?> json) {
    String? str(Object? v) => v is String && v.isNotEmpty ? v : null;
    final profile = json['profile'];
    final p = profile is Map
        ? profile.cast<String, Object?>()
        : const <String, Object?>{};
    // Neuere Bridges legen den Zustand in `state`, ältere nur oben hin.
    final rawState = json['state'];
    final s = rawState is Map
        ? rawState.cast<String, Object?>()
        : const <String, Object?>{};
    final ts = s['timestamp'] ?? json['state_ts'];
    return ProvisioningLogin(
      id: json['id'] as String? ?? '',
      name: str(json['name']) ?? str(p['name']) ?? '',
      phone: str(p['phone']),
      email: str(p['email']),
      username: str(p['username']),
      state: str(s['state_event']) ?? str(json['state_event']) ?? '',
      error: str(s['error']) ?? str(json['state_reason']),
      message: str(s['message']),
      stateAt: ts is num && ts > 0
          ? DateTime.fromMillisecondsSinceEpoch((ts * 1000).round())
          : null,
    );
  }
}

/// Antwort auf `GET /v3/whoami`.
class ProvisioningWhoami {
  final String networkName;
  final List<BridgeLoginFlow> flows;
  final List<ProvisioningLogin> logins;

  const ProvisioningWhoami({
    this.networkName = '',
    this.flows = const [],
    this.logins = const [],
  });

  factory ProvisioningWhoami.fromJson(Map<String, Object?> json) {
    final network = json['network'];
    List<Map<String, Object?>> maps(Object? list) => [
      for (final e in (list is List ? list : const []))
        if (e is Map) e.cast<String, Object?>(),
    ];
    return ProvisioningWhoami(
      networkName: network is Map
          ? (network['displayname'] as String? ?? '')
          : '',
      flows: maps(json['login_flows']).map(BridgeLoginFlow.fromJson).toList(),
      logins: maps(json['logins']).map(ProvisioningLogin.fromJson).toList(),
    );
  }
}

enum LoginStepType {
  userInput('user_input'),
  cookies('cookies'),
  displayAndWait('display_and_wait'),
  complete('complete'),
  unknown('');

  final String wire;
  const LoginStepType(this.wire);

  static LoginStepType parse(Object? s) => values.firstWhere(
    (t) => t.wire == s && t != unknown,
    orElse: () => unknown,
  );
}

/// Was ein `display_and_wait`-Schritt zeigen will.
enum LoginDisplayType { qr, emoji, code, nothing, unknown }

/// Ein Eingabefeld eines `user_input`-Schritts.
class BridgeLoginField {
  /// `username`, `password`, `phone_number`, `email`, `2fa_code`, `token`,
  /// `url`, `domain`, `select`.
  final String type;
  final String id;
  final String name;
  final String description;
  final String? pattern;
  final List<String> options;
  final String? defaultValue;

  const BridgeLoginField({
    required this.type,
    required this.id,
    this.name = '',
    this.description = '',
    this.pattern,
    this.options = const [],
    this.defaultValue,
  });

  factory BridgeLoginField.fromJson(Map<String, Object?> json) {
    final pattern = json['pattern'];
    return BridgeLoginField(
      type: json['type'] as String? ?? 'username',
      id: json['id'] as String? ?? '',
      name: json['name'] as String? ?? '',
      description: json['description'] as String? ?? '',
      pattern: pattern is String && pattern.isNotEmpty ? pattern : null,
      options: [
        for (final o in (json['options'] as List?) ?? const [])
          if (o is String) o,
      ],
      defaultValue: json['default_value'] as String?,
    );
  }

  /// Wird verdeckt eingegeben.
  bool get secret => type == 'password' || type == 'token';

  /// Prüft [value] gegen das Muster der Bridge; null, wenn es passt (oder
  /// das Muster in Dart nicht lesbar ist: dann entscheidet die Bridge).
  String? validate(String value) {
    final p = pattern;
    if (p == null || value.isEmpty) return null;
    try {
      if (!RegExp('^(?:$p)\$').hasMatch(value)) return 'Format stimmt nicht';
    } on FormatException {
      return null;
    }
    return null;
  }
}

/// Ein Schritt einer Anmeldung (`bridgev2.BridgeLoginStep` plus `login_id`).
class BridgeLoginStep {
  /// Kennung des Anmeldevorgangs (nicht des Kontos).
  final String loginId;
  final LoginStepType type;
  final String stepId;
  final String instructions;

  final LoginDisplayType displayType;
  final String? displayData;
  final String? displayImageUrl;

  final List<BridgeLoginField> fields;

  /// Für `cookies`: Seite, auf der man sich anmelden soll.
  final String? cookiesUrl;

  /// Für `complete`: das neue (oder erneuerte) Konto.
  final String? completedLoginId;

  const BridgeLoginStep({
    required this.loginId,
    required this.type,
    required this.stepId,
    this.instructions = '',
    this.displayType = LoginDisplayType.unknown,
    this.displayData,
    this.displayImageUrl,
    this.fields = const [],
    this.cookiesUrl,
    this.completedLoginId,
  });

  factory BridgeLoginStep.fromJson(Map<String, Object?> json) {
    Map<String, Object?> sub(String key) {
      final v = json[key];
      return v is Map ? v.cast<String, Object?>() : const {};
    }

    final display = sub('display_and_wait');
    final input = sub('user_input');
    final cookies = sub('cookies');
    final complete = sub('complete');
    return BridgeLoginStep(
      loginId: json['login_id'] as String? ?? '',
      type: LoginStepType.parse(json['type']),
      stepId: json['step_id'] as String? ?? '',
      instructions: json['instructions'] as String? ?? '',
      displayType: switch (display['type']) {
        'qr' => LoginDisplayType.qr,
        'emoji' => LoginDisplayType.emoji,
        'code' => LoginDisplayType.code,
        'nothing' => LoginDisplayType.nothing,
        _ => LoginDisplayType.unknown,
      },
      displayData: display['data'] as String?,
      displayImageUrl: display['image_url'] as String?,
      fields: [
        for (final f in (input['fields'] as List?) ?? const [])
          if (f is Map) BridgeLoginField.fromJson(f.cast<String, Object?>()),
      ],
      cookiesUrl: cookies['url'] as String?,
      completedLoginId: complete['user_login_id'] as String?,
    );
  }

  /// Ein `code`-Schritt, dessen „Code“ eine Adresse zum Öffnen ist (Gmail:
  /// die Google-Anmeldung, nach der Google auf 127.0.0.1 umleitet).
  bool get displaysUrl =>
      displayType == LoginDisplayType.code &&
      (displayData?.startsWith('https://') ?? false);
}

/// Macht die englischen Markdown-Anleitungen der Bridges lesbar: ohne `**`
/// und Backticks, ohne eingerückte Befehlsblöcke für den Bot-Chat (die
/// braucht in der App niemand).
String plainInstructions(String markdown) {
  final lines = <String>[];
  for (final line in markdown.split('\n')) {
    if (line.startsWith('    ') && line.trim().isNotEmpty) continue;
    lines.add(line.replaceAll('**', '').replaceAll('`', ''));
  }
  return lines.join('\n').replaceAll(RegExp(r'\n{3,}'), '\n\n').trim();
}
