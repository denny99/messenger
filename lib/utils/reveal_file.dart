import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Messenger (Mac): eine gespeicherte Datei im Finder zeigen, mit ihrem
/// Ordner offen (macos/Runner/MainFlutterWindow.swift).
const _channel = MethodChannel('com.deltastone.chat/files');

/// Ob [revealFile] hier geht; nur am Mac.
bool get canRevealFiles => !kIsWeb && Platform.isMacOS;

Future<void> revealFile(String path) =>
    _channel.invokeMethod<void>('reveal', path);
