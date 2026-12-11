import 'dart:ui';
import 'package:flutter/material.dart';

import 'package:kinetic_notes/models/enums.dart';
import 'package:kinetic_notes/services/auth_service.dart';

/// Modal dialog or full screen prompt for verifying Folder or Note PIN / Biometrics.
class LockScreenWidget extends StatefulWidget {
  final LockType lockType;
  final String? storedPinHash;
  final String title;
  final ValueChanged<bool> onResult;

  const LockScreenWidget({
    super.key,
    required this.lockType,
    required this.storedPinHash,
    required this.title,
    required this.onResult,
  });

  /// Displays the lock verification barrier as a dialog.
  static Future<bool> show({
    required BuildContext context,
    required LockType lockType,
    required String? storedPinHash,
    String title = 'Security Verification',
  }) async {
    final result = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => LockScreenWidget(
        lockType: lockType,
        storedPinHash: storedPinHash,
        title: title,
        onResult: (success) => Navigator.of(ctx).pop(success),
      ),
    );
    return result ?? false;
  }

  @override
  State<LockScreenWidget> createState() => _LockScreenWidgetState();
}

class _LockScreenWidgetState extends State<LockScreenWidget> {
  String _enteredPin = '';
  String? _errorMessage;
  bool _isAuthenticating = false;

  @override
  void initState() {
    super.initState();
    if (widget.lockType == LockType.biometric) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _triggerBiometric();
      });
    }
  }

  Future<void> _triggerBiometric() async {
    setState(() => _isAuthenticating = true);
    final success = await AuthService.instance.authenticateWithBiometrics(
      reason: 'Scan your biometric credential to unlock ${widget.title}',
    );
    if (!mounted) return;
    setState(() => _isAuthenticating = false);
    if (success) {
      widget.onResult(true);
    } else {
      setState(() => _errorMessage = 'Biometric authentication failed');
    }
  }

  void _onKeypadTap(String value) {
    if (_enteredPin.length < 6) {
      setState(() {
        _enteredPin += value;
        _errorMessage = null;
      });

      if (_enteredPin.length >= 4 && widget.storedPinHash != null) {
        // Test PIN
        final matches = AuthService.instance
            .hashPin(_enteredPin) == widget.storedPinHash;
        if (matches) {
          widget.onResult(true);
        } else if (_enteredPin.length == 6) {
          setState(() {
            _errorMessage = 'Incorrect PIN';
            _enteredPin = '';
          });
        }
      }
    }
  }

  void _onBackspace() {
    if (_enteredPin.isNotEmpty) {
      setState(() {
        _enteredPin = _enteredPin.substring(0, _enteredPin.length - 1);
        _errorMessage = null;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return BackdropFilter(
      filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
      child: Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        backgroundColor: colorScheme.surface.withValues(alpha: 0.95),
        child: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
              Icon(
                widget.lockType == LockType.biometric
                    ? Icons.fingerprint
                    : Icons.lock_outline,
                size: 48,
                color: colorScheme.primary,
              ),
              const SizedBox(height: 12),
              Text(
                widget.title,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                widget.lockType == LockType.biometric
                    ? 'Authenticate using biometrics or device PIN'
                    : 'Enter PIN to unlock',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 20),

              // PIN dots indicator
              if (widget.lockType == LockType.pin) ...[
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: List.generate(4, (index) {
                    final isFilled = index < _enteredPin.length;
                    return Container(
                      margin: const EdgeInsets.symmetric(horizontal: 8),
                      width: 14,
                      height: 14,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: isFilled
                            ? colorScheme.primary
                            : colorScheme.outlineVariant,
                      ),
                    );
                  }),
                ),
                const SizedBox(height: 16),
              ],

              if (_errorMessage != null)
                Text(
                  _errorMessage!,
                  style: TextStyle(color: colorScheme.error, fontSize: 13),
                ),

              const SizedBox(height: 12),

              // Keypad for PIN
              if (widget.lockType == LockType.pin) _buildKeypad(colorScheme),

              // Biometric retry button
              if (widget.lockType == LockType.biometric)
                ElevatedButton.icon(
                  onPressed: _isAuthenticating ? null : _triggerBiometric,
                  icon: const Icon(Icons.fingerprint),
                  label: Text(_isAuthenticating ? 'Scanning...' : 'Authenticate'),
                  style: ElevatedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 24, vertical: 12),
                  ),
                ),

              const SizedBox(height: 16),
              TextButton(
                onPressed: () => widget.onResult(false),
                child: const Text('Cancel'),
              ),
            ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildKeypad(ColorScheme colorScheme) {
    return Column(
      children: [
        for (var row in [
          ['1', '2', '3'],
          ['4', '5', '6'],
          ['7', '8', '9'],
          ['', '0', 'backspace']
        ])
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: row.map((key) {
                if (key.isEmpty) {
                  return const SizedBox(width: 60, height: 60);
                }
                if (key == 'backspace') {
                  return IconButton(
                    iconSize: 26,
                    icon: const Icon(Icons.backspace_outlined),
                    onPressed: _onBackspace,
                  );
                }
                return SizedBox(
                  width: 60,
                  height: 60,
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      shape: const CircleBorder(),
                      padding: EdgeInsets.zero,
                    ),
                    onPressed: () => _onKeypadTap(key),
                    child: Text(
                      key,
                      style: const TextStyle(
                          fontSize: 22, fontWeight: FontWeight.w600),
                    ),
                  ),
                );
              }).toList(),
            ),
          )
      ],
    );
  }
}
