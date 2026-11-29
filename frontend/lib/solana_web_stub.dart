// Stub no-op para entornos no web (tests unitarios en VM y móvil sin bridge).

const _webOnly = 'Solo disponible en el navegador web';

class SolanaWeb {
  SolanaWeb._();

  static void setBackendBase(String url) {}

  static Map<String, dynamic> detect() => {'found': false, 'name': null, 'wallets': <String>[]};

  static Future<Map<String, dynamic>> connect([String preferred = '']) async => {'connected': false, 'error': _webOnly};

  static Future<Map<String, dynamic>> autoConnect() async => {'connected': false};

  static void saveProfileName(String name) {}

  static Future<void> disconnect() async {}

  static Future<Map<String, dynamic>> getBalance(String pubkey) async => {'sol': 0.0, 'lamports': 0};

  static Future<Map<String, dynamic>> getTokenBalance(String pubkey, String mint) async => {'amount': 0.0, 'decimals': 6};

  static Map<String, dynamic> getConnectedKey() => {'connected': false, 'publicKey': null};

  static Future<Map<String, dynamic>> signMessage(String message) async => {'error': _webOnly};

  static Map<String, dynamic> getCluster() => {'cluster': 'devnet', 'rpc': 'https://api.devnet.solana.com'};

  static Future<Map<String, dynamic>> getTransaction(String sig) async => {'found': false};

  static Future<Map<String, dynamic>> signAndSendSerialized(String txBase64) async => {'success': false, 'error': _webOnly};

  static void googlePreload() {}

  static Future<Map<String, dynamic>> googleAccessToken(String clientId) async => {'error': _webOnly};

  static void openUrl(String url) {}

  static void openDeepLink(String url) {}

  static void registerEventListeners({void Function(String? pubkey)? onAccountChanged, void Function()? onDisconnected}) {}
}
