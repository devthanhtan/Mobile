import 'package:flutter/material.dart';

import '../../constants.dart';

Future<bool> confirmGameNavigation(
  BuildContext context, {
  required String destination,
  required String title,
  required String message,
  required String confirmLabel,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: GameConstants.pixelInk,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: const BorderSide(color: GameConstants.pixelGold, width: 2),
        ),
        title: Text(
          title,
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.bold,
            fontSize: 20,
          ),
        ),
        content: Text(
          message,
          style: const TextStyle(color: Colors.white70, fontSize: 14),
        ),
        actions: [
          TextButton(
            key: const Key('cancel_navigation'),
            onPressed: () => Navigator.of(dialogContext).pop(false),
            style: TextButton.styleFrom(foregroundColor: Colors.white70),
            child: const Text('Ở lại'),
          ),
          FilledButton(
            key: ValueKey('confirm_$destination'),
            style: FilledButton.styleFrom(
              backgroundColor: GameConstants.pixelGold,
              foregroundColor: GameConstants.pixelInk,
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(confirmLabel),
          ),
        ],
      ),
    ) ??
    false;
