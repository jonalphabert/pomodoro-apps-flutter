import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../poc_log.dart';
import '../poc_tokens.dart';

/// Scrollable evidence log with a copy button (paste into the report).
class LogView extends StatelessWidget {
  const LogView({super.key, this.filter});
  final List<String>? filter;

  @override
  Widget build(BuildContext context) {
    final tk = PocTokens.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: tk.surfaceAlt,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: [
          Row(
            children: [
              const SizedBox(width: 12),
              Text(
                'Evidence log',
                style: TextStyle(
                  color: tk.textSecondary,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const Spacer(),
              IconButton(
                tooltip: 'Copy log',
                icon: const Icon(Icons.copy),
                onPressed: () => Clipboard.setData(
                  ClipboardData(text: PocLog.instance.dump()),
                ),
              ),
            ],
          ),
          Expanded(
            child: ListenableBuilder(
              listenable: PocLog.instance,
              builder: (context, _) {
                final lines = PocLog.instance.lines
                    .where(
                      (l) =>
                          filter == null ||
                          filter!.any((f) => l.contains('[$f]')),
                    )
                    .toList()
                    .reversed
                    .toList();
                return ListView.builder(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                  itemCount: lines.length,
                  itemBuilder: (_, i) => Text(
                    lines[i],
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 12,
                      color: tk.textPrimary,
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
