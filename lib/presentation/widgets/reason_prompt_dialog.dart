import 'package:flutter/material.dart';

/// Prompts the operator for explicit confirmation and a mandatory reason
/// before modifying a Finalized daily record or deleting an adjustment.
Future<String?> showReasonPromptDialog(
  BuildContext context, {
  required String title,
  required String message,
  String confirmLabel = 'Confirm & Save',
}) async {
  final controller = TextEditingController();
  String? errorText;

  return showDialog<String>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) => AlertDialog(
        title: Row(
          children: [
            const Icon(Icons.warning_amber_rounded, color: Colors.orange),
            const SizedBox(width: 8),
            Expanded(child: Text(title)),
          ],
        ),
        content: SizedBox(
          width: 440,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(message),
              const SizedBox(height: 14),
              TextField(
                controller: controller,
                autofocus: true,
                maxLines: 2,
                decoration: InputDecoration(
                  labelText: 'Mandatory Reason *',
                  hintText: 'e.g., Corrected bag count from weighbridge slip #42',
                  errorText: errorText,
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(null),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final reason = controller.text.trim();
              if (reason.isEmpty) {
                setState(() => errorText = 'Please enter a reason.');
                return;
              }
              Navigator.of(ctx).pop(reason);
            },
            child: Text(confirmLabel),
          ),
        ],
      ),
    ),
  );
}
