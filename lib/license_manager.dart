// lib/license_manager.dart
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:crypto/crypto.dart' as crypto;
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'license_config.dart';

class LicenseManager extends ChangeNotifier {
  static final LicenseManager _instance = LicenseManager._();
  factory LicenseManager() => _instance;
  LicenseManager._();

  static const _channel = MethodChannel('badmincab/device');
  static const _pStart = 'lic2_start';
  static const _pLast = 'lic2_last';
  static const _pNumber = 'lic2_number';
  static const _pPro = 'lic2_pro';
  static const _productIds = {
    LicenseConfig.founderProduct,
    LicenseConfig.introProduct,
    LicenseConfig.regularProduct,
  };

  late SharedPreferences _prefs;
  String _deviceId = '';
  int? _start;
  int? _number;
  int _last = 0;
  int _offset = 0; // server time minus phone time
  bool _synced = false;

  bool ready = false;
  bool isPro = false;
  String? message;

  Future<void>? _init;
  Future<void> init() => _init ??= _load();

  int get _now {
    final t = DateTime.now().millisecondsSinceEpoch + _offset;
    // Offline: never let the clock go backwards.
    return _synced ? t : max(t, _last);
  }

  Duration get trialLeft {
    final start = _start;
    if (start == null) return Duration.zero;
    final end = start + LicenseConfig.trialMinutes * 60000;
    return Duration(milliseconds: max(0, end - _now));
  }

  bool get isActive => isPro || trialLeft > Duration.zero;

  Future<void> _load() async {
    // Windows builds are licensed separately.
    if (Platform.isWindows) {
      await Future<void>.value(); // notify after the caller finishes
      isPro = true;
      ready = true;
      notifyListeners();
      return;
    }
    try {
      _prefs = await SharedPreferences.getInstance();
      _deviceId = await _readDeviceId();
      _start = _prefs.getInt(_pStart);
      _last = _prefs.getInt(_pLast) ?? 0;
      _number = _prefs.getInt(_pNumber);
      // Tied to this phone, so a restored backup can't unlock another one.
      isPro = _prefs.getString(_pPro) == _deviceId;

      InAppPurchase.instance.purchaseStream.listen(
        _onPurchases,
        onError: (Object e) => debugPrint('Purchase stream error: $e'),
      );

      // Fresh install: ask the server first, so a reinstall stays expired.
      if (_start == null) {
        await sync();
      } else {
        unawaited(sync());
      }
      if (_start == null) {
        _start = _now; // offline: provisional, corrected on the next sync
        await _prefs.setInt(_pStart, _start!);
      }
      if (!isPro) unawaited(restore());
    } catch (e) {
      debugPrint('License load failed: $e');
    }
    ready = true;
    notifyListeners();
  }

  Future<String> _readDeviceId() async {
    String? raw;
    try {
      raw = await _channel.invokeMethod<String>('androidId');
    } catch (e) {
      debugPrint('No Android ID: $e');
    }
    if (raw == null || raw.isEmpty) {
      raw = _prefs.getString('lic2_fallback_id');
      if (raw == null) {
        raw = '${DateTime.now().microsecondsSinceEpoch}-'
            '${Random.secure().nextInt(1 << 32)}';
        await _prefs.setString('lic2_fallback_id', raw);
      }
    }
    return crypto.sha256.convert(utf8.encode('badmincab|$raw')).toString();
  }

  /// Registers this phone and reads back its trial start and install number.
  Future<bool> sync() async {
    if (Platform.isWindows) return false;
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 5);
    try {
      Future<String> send() async {
        final req = await client.postUrl(Uri.parse(LicenseConfig.serverUrl));
        req.headers.contentType = ContentType.json;
        req.write(jsonEncode({'id': _deviceId, 'start': _start}));
        final res = await req.close();
        if (res.statusCode != 200) {
          throw HttpException('Status ${res.statusCode}');
        }
        return res.transform(utf8.decoder).join();
      }

      final body = await send().timeout(const Duration(seconds: 8));
      final data = jsonDecode(body) as Map<String, dynamic>;
      final now = data['now'] as int;
      _start = data['firstSeen'] as int;
      _number = data['number'] as int;
      _offset = now - DateTime.now().millisecondsSinceEpoch;
      _synced = true;
      _last = now;
      await _prefs.setInt(_pStart, _start!);
      await _prefs.setInt(_pNumber, _number!);
      await _prefs.setInt(_pLast, _last);
      notifyListeners();
      return true;
    } catch (e) {
      debugPrint('License sync failed: $e');
      return false;
    } finally {
      client.close(force: true);
    }
  }

  /// Remembers the latest time seen.
  Future<void> tick() async {
    if (!ready || Platform.isWindows) return;
    _last = _now;
    await _prefs.setInt(_pLast, _last);
  }

  String get _offeredProductId {
    if (_number! <= LicenseConfig.founderLimit) {
      return LicenseConfig.founderProduct;
    }
    return _now < LicenseConfig.introEnds.millisecondsSinceEpoch
        ? LicenseConfig.introProduct
        : LicenseConfig.regularProduct;
  }

  /// Debug builds only: unlock Pro without Google Play.
  Future<void> debugUnlock() async {
    if (!kDebugMode) return;
    isPro = true;
    message = null;
    await _prefs.setString(_pPro, _deviceId);
    notifyListeners();
  }

  /// Debug builds only: which price this phone would be offered.
  String get debugOfferInfo => _number == null
      ? 'No server record yet'
      : 'Phone #$_number would be offered $_offeredProductId';

  /// The product this phone should be offered, or null if unavailable.
  Future<ProductDetails?> offer() async {
    try {
      await init();
      if (_number == null && !await sync()) return null;
      if (!await InAppPurchase.instance.isAvailable()) return null;
      final res = await InAppPurchase.instance
          .queryProductDetails({_offeredProductId});
      return res.productDetails.isEmpty ? null : res.productDetails.first;
    } catch (e) {
      debugPrint('Product query failed: $e');
      return null;
    }
  }

  Future<void> buy(ProductDetails product) async {
    message = null;
    try {
      await InAppPurchase.instance.buyNonConsumable(
          purchaseParam: PurchaseParam(productDetails: product));
    } catch (e) {
      message = 'Could not start the purchase: $e';
      notifyListeners();
    }
  }

  Future<void> restore() async {
    try {
      await InAppPurchase.instance.restorePurchases();
    } catch (e) {
      debugPrint('Restore failed: $e');
    }
  }

  Future<void> _onPurchases(List<PurchaseDetails> purchases) async {
    for (final p in purchases) {
      if (_productIds.contains(p.productID) &&
          (p.status == PurchaseStatus.purchased ||
              p.status == PurchaseStatus.restored)) {
        isPro = true;
        message = null;
        await _prefs.setString(_pPro, _deviceId);
      } else if (p.status == PurchaseStatus.pending) {
        message = 'Payment pending. Pro unlocks once it completes.';
      } else if (p.status == PurchaseStatus.error) {
        message = p.error?.message ?? 'Purchase failed.';
      }
      // Unacknowledged purchases are refunded by Google.
      if (p.pendingCompletePurchase) {
        await InAppPurchase.instance.completePurchase(p);
      }
    }
    notifyListeners();
  }

  String get statusText {
    if (isPro) return 'Pro – unlocked';
    final left = trialLeft;
    if (left == Duration.zero) return 'Trial ended';
    if (left.inDays >= 1) return 'Trial – ${left.inDays} day(s) left';
    if (left.inHours >= 1) return 'Trial – ${left.inHours} hour(s) left';
    return 'Trial – ${left.inMinutes + 1} minute(s) left';
  }
}
