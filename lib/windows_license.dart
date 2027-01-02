// lib/windows_license.dart
// Licence keys for the Windows version. Only the PUBLIC key lives here.
import 'dart:convert';
import 'dart:io';
import 'package:cryptography/cryptography.dart';

class WindowsLicense {
  /// Paste the value printed by: dart run tools/make_key.dart init
  static const publicKey = 'JXuIqBT39zPZ8YlKJzd8XWmyPS7bRUdToUhbR69rPHQ=';

  /// Windows' own ID for this installation. It survives reinstalling the app.
  static Future<String?> machineId() async {
    final result = await Process.run('reg', [
      'query',
      r'HKLM\SOFTWARE\Microsoft\Cryptography',
      '/v',
      'MachineGuid',
      '/reg:64',
    ]);
    return RegExp(r'MachineGuid\s+REG_SZ\s+(\S+)')
        .firstMatch('${result.stdout}')
        ?.group(1);
  }

  /// The short code the customer sends you, e.g. 1A2B-3C4D-5E6F-7A8B
  static String code(String deviceId) {
    final c = deviceId.substring(0, 16).toUpperCase();
    return '${c.substring(0, 4)}-${c.substring(4, 8)}-'
        '${c.substring(8, 12)}-${c.substring(12)}';
  }

  static Future<bool> isValid(String deviceId, String? key) async {
    if (key == null) return false;
    try {
      return await Ed25519().verify(
        utf8.encode('BadminCAB|windows|${code(deviceId)}'),
        signature: Signature(
          base64Url.decode(base64Url.normalize(key)),
          publicKey: SimplePublicKey(base64Url.decode(publicKey),
              type: KeyPairType.ed25519),
        ),
      );
    } catch (_) {
      return false;
    }
  }
}
