// Bridge multiplataforma para Solana: usa dart:js_interop en Web y stub seguro en VM/tests.
export 'solana_web_stub.dart'
    if (dart.library.js_interop) 'solana_web_browser.dart';
