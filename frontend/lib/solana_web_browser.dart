// Bridge Dart ↔ JavaScript para wallets Solana (Phantom, Solflare, Backpack).
// Funciona en Flutter Web vía dart:js_interop con solana_bridge.js.

@JS()
library;

import 'dart:convert';
import 'dart:js_interop';

@JS('solanaSetBackendBase')
external void _jsSetBackendBase(JSString url);

@JS('solanaDetect')
external JSString _jsDetect();

@JS('solanaConnect')
external JSPromise<JSString> _jsConnect(JSString preferredName);

@JS('solanaAutoConnect')
external JSPromise<JSString> _jsAutoConnect();

@JS('solanaSaveProfileName')
external JSString _jsSaveProfileName(JSString name);

@JS('solanaDisconnect')
external JSPromise<JSString> _jsDisconnect();

@JS('solanaGetBalance')
external JSPromise<JSString> _jsGetBalance(JSString pubkey);

@JS('solanaGetTokenBalance')
external JSPromise<JSString> _jsGetTokenBalance(JSString pubkey, JSString mint);

@JS('solanaGetConnectedKey')
external JSString _jsGetConnectedKey();

@JS('solanaSignMessage')
external JSPromise<JSString> _jsSignMessage(JSString message);

@JS('solanaGetCluster')
external JSString _jsGetCluster();

@JS('solanaGetTransaction')
external JSPromise<JSString> _jsGetTransaction(JSString signature);

@JS('solanaSendSOL')
external JSPromise<JSString> _jsSendSOL(JSString toAddress, JSNumber solAmount, JSString groupName);

@JS('solanaRequestRefund')
external JSPromise<JSString> _jsRequestRefund(JSString toAddress, JSNumber solAmount, JSString reason);

@JS('solanaRequestRefundUSDC')
external JSPromise<JSString> _jsRequestRefundUSDC(JSString toAddress, JSNumber usdcAmount, JSString reason);

@JS('solanaSettleVault')
external JSPromise<JSString> _jsSettleVault(JSString toAddress, JSNumber solAmount, JSString groupName);

@JS('solanaSettleVaultUSDC')
external JSPromise<JSString> _jsSettleVaultUSDC(JSString toAddress, JSNumber usdcAmount, JSString groupName);

@JS('solanaGetVaultInfo')
external JSPromise<JSString> _jsGetVaultInfo();

@JS('solanaSendUSDC')
external JSPromise<JSString> _jsSendUSDC(JSString toAddress, JSNumber usdcAmount, JSString groupName);

@JS('solanaOpenUrl')
external void _jsOpenUrl(JSString url);

@JS('onSolanaAccountChanged')
external set _onAccountChanged(JSFunction? fn);

@JS('onSolanaDisconnect')
external set _onDisconnect(JSFunction? fn);

class SolanaWeb {
  SolanaWeb._();

  static const String vaultAddress = 'EPC7ubtrFKsYAKrtcooeq73gN9U3tJgDMskfvHkZmBqP';

  /// Hace que el bridge JS use el mismo backend que el cliente Dart.
  static void setBackendBase(String url) {
    try {
      _jsSetBackendBase(url.toJS);
    } catch (_) {}
  }

  static Map<String, dynamic> detect() {
    try {
      return _parse(_jsDetect().toDart);
    } catch (e) {
      return {'found': false, 'error': e.toString()};
    }
  }

  static Future<Map<String, dynamic>> connect([String preferred = '']) async {
    try {
      final r = await _jsConnect(preferred.toJS).toDart;
      return _parse(r.toDart);
    } catch (e) {
      return {'connected': false, 'error': e.toString()};
    }
  }

  static Future<Map<String, dynamic>> autoConnect() async {
    try {
      final r = await _jsAutoConnect().toDart;
      return _parse(r.toDart);
    } catch (e) {
      return {'connected': false, 'error': e.toString()};
    }
  }

  static void saveProfileName(String name) {
    try {
      _jsSaveProfileName(name.toJS);
    } catch (_) {}
  }

  static Future<void> disconnect() async {
    try {
      await _jsDisconnect().toDart;
    } catch (_) {}
  }

  static Future<Map<String, dynamic>> getBalance(String pubkey) async {
    try {
      final r = await _jsGetBalance(pubkey.toJS).toDart;
      return _parse(r.toDart);
    } catch (e) {
      return {'sol': 0.0, 'lamports': 0, 'error': e.toString()};
    }
  }

  static Future<Map<String, dynamic>> getTokenBalance(String pubkey, String mint) async {
    try {
      final r = await _jsGetTokenBalance(pubkey.toJS, mint.toJS).toDart;
      return _parse(r.toDart);
    } catch (e) {
      return {'amount': 0.0, 'decimals': 6, 'error': e.toString()};
    }
  }

  static Map<String, dynamic> getConnectedKey() {
    try {
      return _parse(_jsGetConnectedKey().toDart);
    } catch (e) {
      return {'connected': false, 'publicKey': null};
    }
  }

  static Future<String?> signMessage(String message) async {
    try {
      final r = await _jsSignMessage(message.toJS).toDart;
      final map = _parse(r.toDart);
      return map['signature'] as String?;
    } catch (_) {
      return null;
    }
  }

  static Map<String, dynamic> getCluster() {
    try {
      return _parse(_jsGetCluster().toDart);
    } catch (_) {
      return {'cluster': 'devnet', 'rpc': 'https://api.devnet.solana.com'};
    }
  }

  static Future<Map<String, dynamic>> getTransaction(String sig) async {
    try {
      final r = await _jsGetTransaction(sig.toJS).toDart;
      return _parse(r.toDart);
    } catch (e) {
      return {'found': false, 'error': e.toString()};
    }
  }

  static Future<Map<String, dynamic>> sendSOL(String toAddress, double solAmount, {String groupName = ''}) async {
    try {
      final r = await _jsSendSOL(toAddress.toJS, solAmount.toJS, groupName.toJS).toDart;
      return _parse(r.toDart);
    } catch (e) {
      return {'success': false, 'error': e.toString()};
    }
  }

  static Future<Map<String, dynamic>> requestRefund(String toAddress, double solAmount, {String reason = 'cancelación'}) async {
    try {
      final r = await _jsRequestRefund(toAddress.toJS, solAmount.toJS, reason.toJS).toDart;
      return _parse(r.toDart);
    } catch (e) {
      return {'success': false, 'error': e.toString()};
    }
  }

  static Future<Map<String, dynamic>> settleVault(String toAddress, double solAmount, {String groupName = ''}) async {
    try {
      final r = await _jsSettleVault(toAddress.toJS, solAmount.toJS, groupName.toJS).toDart;
      return _parse(r.toDart);
    } catch (e) {
      return {'success': false, 'error': e.toString()};
    }
  }

  static Future<Map<String, dynamic>> sendUSDC(String toAddress, double usdcAmount, {String groupName = ''}) async {
    try {
      final r = await _jsSendUSDC(toAddress.toJS, usdcAmount.toJS, groupName.toJS).toDart;
      return _parse(r.toDart);
    } catch (e) {
      return {'success': false, 'error': e.toString()};
    }
  }

  static Future<Map<String, dynamic>> requestRefundUSDC(String toAddress, double usdcAmount, {String reason = 'cancelación'}) async {
    try {
      final r = await _jsRequestRefundUSDC(toAddress.toJS, usdcAmount.toJS, reason.toJS).toDart;
      return _parse(r.toDart);
    } catch (e) {
      return {'success': false, 'error': e.toString()};
    }
  }

  static Future<Map<String, dynamic>> settleVaultUSDC(String toAddress, double usdcAmount, {String groupName = ''}) async {
    try {
      final r = await _jsSettleVaultUSDC(toAddress.toJS, usdcAmount.toJS, groupName.toJS).toDart;
      return _parse(r.toDart);
    } catch (e) {
      return {'success': false, 'error': e.toString()};
    }
  }

  static Future<Map<String, dynamic>> getVaultInfo() async {
    try {
      final r = await _jsGetVaultInfo().toDart;
      return _parse(r.toDart);
    } catch (e) {
      return {'exists': false, 'error': e.toString()};
    }
  }

  static void openUrl(String url) {
    try {
      _jsOpenUrl(url.toJS);
    } catch (_) {}
  }

  static void registerEventListeners({
    void Function(String? pubkey)? onAccountChanged,
    void Function()? onDisconnected,
  }) {
    try {
      _onAccountChanged = onAccountChanged == null
          ? null
          : ((JSString pk) {
              final s = pk.toDart;
              onAccountChanged(s.isEmpty ? null : s);
            }).toJS;
      _onDisconnect = onDisconnected == null
          ? null
          : (() {
              onDisconnected();
            }).toJS;
    } catch (_) {}
  }

  static Map<String, dynamic> _parse(String json) =>
      jsonDecode(json) as Map<String, dynamic>;
}
