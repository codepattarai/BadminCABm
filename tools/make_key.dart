// tools/make_key.dart  -  run only by you, from the project folder.
//   dart run tools/make_key.dart init                  (once)
//   dart run tools/make_key.dart 1A2B-3C4D-5E6F-7A8B   (per laptop)
import 'dart:convert';
import 'dart:io';
import 'package:cryptography/cryptography.dart';

const secretPath = '../keys/windows_license.key'; // outside the project

Future<void> main(List<String> args) async {
  if (args.length != 1) {
    print('Usage: dart run tools/make_key.dart init | <laptop code>');
    exit(1);
  }
  final algorithm = Ed25519();
  final file = File(secretPath);

  if (args.first == 'init') {
    if (file.existsSync()) {
      print('Key already exists at $secretPath. Not overwriting it.');
    } else {
      final pair = await algorithm.newKeyPair();
      file.parent.createSync(recursive: true);
      file.writeAsStringSync(
          base64Url.encode(await pair.extractPrivateKeyBytes()));
      print('Private key saved to $secretPath. BACK IT UP.');
    }
  } else if (!file.existsSync()) {
    print('No private key. Run "init" first.');
    exit(1);
  }

  final pair = await algorithm
      .newKeyPairFromSeed(base64Url.decode(file.readAsStringSync().trim()));

  if (args.first == 'init') {
    final public = await pair.extractPublicKey();
    print('Public key for lib/windows_license.dart:');
    print(base64Url.encode(public.bytes));
    return;
  }

  final code = args.first.trim().toUpperCase();
  if (!RegExp(r'^[0-9A-F]{4}(-[0-9A-F]{4}){3}$').hasMatch(code)) {
    print('That does not look like a laptop code.');
    exit(1);
  }
  final signature = await algorithm
      .sign(utf8.encode('BadminCAB|windows|$code'), keyPair: pair);
  print('Licence key for $code:');
  print(base64Url.encode(signature.bytes));
}
