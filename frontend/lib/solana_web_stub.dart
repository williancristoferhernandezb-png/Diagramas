// Stub no-op para entornos no web (tests unitarios en VM).

class SolanaWeb {
  SolanaWeb._();

  static const String vaultAddress = 'EPC7ubtrFKsYAKrtcooeq73gN9U3tJgDMskfvHkZmBqP';

  static void setBackendBase(String url) {}

  static Map<String, dynamic> detect() => {'found': false, 'name': null, 'wallets': <String>[]};

  static Future<Map<String, dynamic>> connect([String preferred = '']) async =>
      {'connected': false, 'error': 'Solo disponible en navegador web'};

  static Future<Map<String, dynamic>> autoConnect() async => {'connected': false};

  static void saveProfileName(String name) {}

  static Future<void> disconnect() async {}

  static Future<Map<String, dynamic>> getBalance(String pubkey) async =>
      {'sol': 0.0, 'lamports': 0};

  static Future<Map<String, dynamic>> getTokenBalance(String pubkey, String mint) async =>
      {'amount': 0.0, 'decimals': 6};

  static Map<String, dynamic> getConnectedKey() => {'connected': false, 'publicKey': null};

  static Future<String?> signMessage(String message) async => null;

  static Map<String, dynamic> getCluster() =>
      {'cluster': 'devnet', 'rpc': 'https://api.devnet.solana.com'};

  static Future<Map<String, dynamic>> getTransaction(String sig) async => {'found': false};

  static Future<Map<String, dynamic>> sendSOL(String toAddress, double solAmount, {String groupName = ''}) async =>
      {'success': false, 'error': 'Solo disponible en navegador web'};

  static Future<Map<String, dynamic>> requestRefund(String toAddress, double solAmount, {String reason = 'cancelación'}) async =>
      {'success': false, 'error': 'Solo disponible en navegador web'};

  static Future<Map<String, dynamic>> settleVault(String toAddress, double solAmount, {String groupName = ''}) async =>
      {'success': false, 'error': 'Solo disponible en navegador web'};

  static Future<Map<String, dynamic>> sendUSDC(String toAddress, double usdcAmount, {String groupName = ''}) async =>
      {'success': false, 'error': 'Solo disponible en navegador web'};

  static Future<Map<String, dynamic>> requestRefundUSDC(String toAddress, double usdcAmount, {String reason = 'cancelación'}) async =>
      {'success': false, 'error': 'Solo disponible en navegador web'};

  static Future<Map<String, dynamic>> settleVaultUSDC(String toAddress, double usdcAmount, {String groupName = ''}) async =>
      {'success': false, 'error': 'Solo disponible en navegador web'};

  static Future<Map<String, dynamic>> getVaultInfo() async => {'exists': false};

  static void openUrl(String url) {}

  static void registerEventListeners({
    void Function(String? pubkey)? onAccountChanged,
    void Function()? onDisconnected,
  }) {}
}
