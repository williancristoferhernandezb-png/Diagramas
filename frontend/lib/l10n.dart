import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum AppLang { es, en }

/// Internacionalización ligera (ES / EN) sin dependencias externas.
/// Detecta el idioma del sistema/navegador y permite cambiarlo en vivo.
class L10n {
  static const _prefKey = 'pernil_lang';
  static AppLang current = _detectSystem();

  static AppLang _detectSystem() {
    try {
      final code = PlatformDispatcher.instance.locale.languageCode.toLowerCase();
      return code.startsWith('en') ? AppLang.en : AppLang.es;
    } catch (_) {
      return AppLang.es;
    }
  }

  static bool get isEn => current == AppLang.en;
  static String get code => isEn ? 'en' : 'es';

  /// Devuelve el texto en español o inglés según el idioma activo.
  static String t(String es, String en) => isEn ? en : es;

  static Future<void> loadSaved() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_prefKey);
      if (saved == 'en') current = AppLang.en;
      if (saved == 'es') current = AppLang.es;
    } catch (_) {}
  }

  static Future<void> save(AppLang lang) async {
    current = lang;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefKey, lang == AppLang.en ? 'en' : 'es');
    } catch (_) {}
  }

  /// Traduce mensajes frecuentes del backend cuando la app está en inglés.
  static String serverMsg(String msg) {
    if (!isEn || msg.isEmpty) return msg;
    const exact = <String, String>{
      'Correo inválido': 'Invalid email address',
      'Código incorrecto': 'Invalid code',
      'El código expiró. Pide uno nuevo.': 'Code expired. Request a new one.',
      'Demasiados intentos. Pide un código nuevo.': 'Too many attempts. Request a new code.',
      'La contraseña debe tener al menos 8 caracteres': 'Password must be at least 8 characters',
      'La contraseña es demasiado larga': 'Password is too long',
      'Ya existe una cuenta con ese correo. Inicia sesión.': 'An account with this email already exists. Sign in instead.',
      'Correo o contraseña incorrectos. Si creaste la cuenta con Google, con código o con wallet, entra por ese método.':
          'Incorrect email or password. If you signed up with Google, email code, or wallet, use that method.',
      'La sesión expiró, entra de nuevo': 'Session expired, please sign in again',
      'Sesión inválida': 'Invalid session',
      'No encontramos ese bote': 'Pot not found',
      'No tienes permiso para esto': 'You do not have permission for this action',
      'Ya estás dentro de este bote': 'You are already in this pot',
      'La bóveda del servidor no está lista': 'Server vault is not ready',
      'La transacción aún no aparece en la red. Reintenta en unos segundos.':
          'Transaction is not on-chain yet. Retry in a few seconds.',
      'La transacción falló en la red': 'Transaction failed on Solana',
      'La transacción no corresponde a este cobro': 'Transaction does not match this payment request',
      'La transacción no envía fondos a la bóveda': 'Transaction does not send funds to the vault',
      'El monto recibido es menor a la cuota': 'Received amount is less than the quota',
    };
    return exact[msg] ?? msg;
  }
}

/// Selector compacto ES / EN para barra superior o ajustes.
class LangToggle extends StatelessWidget {
  final VoidCallback onChanged;
  final ValueChanged<AppLang>? onSelect;
  const LangToggle({super.key, required this.onChanged, this.onSelect});

  @override
  Widget build(BuildContext context) {
    Widget chip(AppLang lang, String label) {
      final active = L10n.current == lang;
      return InkWell(
        onTap: active
            ? null
            : () {
                if (onSelect != null) {
                  onSelect!(lang);
                } else {
                  L10n.save(lang);
                  onChanged();
                }
              },
        borderRadius: BorderRadius.circular(99),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
          decoration: BoxDecoration(
            color: active ? const Color(0x289945FF) : Colors.transparent,
            borderRadius: BorderRadius.circular(99),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: active ? FontWeight.w700 : FontWeight.w500,
              color: active ? const Color(0xFFF5F5F7) : const Color(0x99EBEBF5),
              letterSpacing: 0.4,
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(99),
        border: Border.all(color: Colors.white.withValues(alpha: 0.09)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [chip(AppLang.es, 'ES'), chip(AppLang.en, 'EN')],
      ),
    );
  }
}
