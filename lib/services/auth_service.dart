import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:local_auth/local_auth.dart';

import 'package:kinetic_notes/models/enums.dart';

/// Authentication service for biometric and PIN verification.
///
/// Uses the [local_auth] package for system-level biometric prompts and
/// the [crypto] package for SHA-256 PIN hashing and comparison.
class AuthService {
  AuthService._internal();

  static final AuthService _instance = AuthService._internal();

  /// Singleton accessor.
  static AuthService get instance => _instance;

  final LocalAuthentication _localAuth = LocalAuthentication();

  // ---------------------------------------------------------------------------
  // Biometric helpers
  // ---------------------------------------------------------------------------

  /// Returns `true` if the device supports biometric authentication and
  /// at least one biometric is enrolled.
  Future<bool> isBiometricAvailable() async {
    try {
      final bool canCheckBiometrics = await _localAuth.canCheckBiometrics;
      final bool isDeviceSupported = await _localAuth.isDeviceSupported();
      if (!canCheckBiometrics || !isDeviceSupported) {
        return false;
      }
      final List<BiometricType> available =
          await _localAuth.getAvailableBiometrics();
      return available.isNotEmpty;
    } on PlatformException {
      return false;
    }
  }

  /// Triggers the system biometric prompt and returns `true` on success.
  ///
  /// [reason] is the message displayed to the user while the biometric
  /// dialog is visible.
  Future<bool> authenticateWithBiometrics({
    String reason = 'Please authenticate to access this content',
  }) async {
    try {
      return await _localAuth.authenticate(
        localizedReason: reason,
        options: const AuthenticationOptions(
          stickyAuth: true,
          biometricOnly: true,
        ),
      );
    } on PlatformException {
      return false;
    }
  }

  // ---------------------------------------------------------------------------
  // PIN helpers
  // ---------------------------------------------------------------------------

  /// Hashes [pin] with SHA-256 and returns the hex digest.
  String hashPin(String pin) {
    final bytes = utf8.encode(pin);
    final digest = sha256.convert(bytes);
    return digest.toString();
  }

  /// Returns `true` if the SHA-256 hash of [inputPin] matches
  /// [storedPinHash].
  Future<bool> authenticateWithPin(
    String inputPin,
    String storedPinHash,
  ) async {
    final inputHash = hashPin(inputPin);
    return inputHash == storedPinHash;
  }

  // ---------------------------------------------------------------------------
  // Unified entry point
  // ---------------------------------------------------------------------------

  /// Dispatches to biometric or PIN authentication based on [type].
  ///
  /// * [LockType.biometric] → calls [authenticateWithBiometrics].
  /// * [LockType.pin] → calls [authenticateWithPin] (requires [inputPin] and
  ///   [storedPinHash]).
  /// * [LockType.none] → returns `true` immediately (no lock).
  Future<bool> authenticate(
    LockType type,
    String? storedPinHash, {
    String? inputPin,
  }) async {
    switch (type) {
      case LockType.none:
        return true;
      case LockType.biometric:
        return authenticateWithBiometrics();
      case LockType.pin:
        if (inputPin == null || storedPinHash == null) {
          return false;
        }
        return authenticateWithPin(inputPin, storedPinHash);
    }
  }
}
