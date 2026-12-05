import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';

/// Security-related utilities for PIN hashing and backup key generation.
class SecurityUtils {
  SecurityUtils._();

  // ── PIN Hashing ────────────────────────────────────────────────────────

  /// Hashes a [pin] using SHA-256 with a static application-scoped salt.
  ///
  /// Returns the hex-encoded digest string.
  static String hashPin(String pin) {
    final bytes = utf8.encode('KN_SALT_v1::$pin');
    final digest = sha256.convert(bytes);
    return digest.toString();
  }

  /// Returns `true` when [input] hashes to the same value as [hash].
  static bool verifyPin(String input, String hash) {
    return hashPin(input) == hash;
  }

  // ── Backup Encryption Key ──────────────────────────────────────────────

  /// Generates a random 32-character alphanumeric key suitable for backup
  /// encryption.
  ///
  /// Uses [Random.secure] for cryptographically strong random values.
  static String generateBackupEncryptionKey() {
    const chars =
        'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789';
    final rng = Random.secure();
    return List.generate(32, (_) => chars[rng.nextInt(chars.length)]).join();
  }
}
