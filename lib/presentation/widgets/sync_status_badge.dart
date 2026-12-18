import 'package:material_ui/material_ui.dart';

import '../../domain/entities/contact.dart';

/// Compact pill showing per-row synchronization status (`synced` / `pending` / `failed`).
class SyncStatusBadge extends StatelessWidget {
  const SyncStatusBadge({
    super.key,
    required this.status,
    this.compact = true,
  });

  final SyncStatus status;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    final (IconData icon, Color bg, Color fg, String label) = switch (status) {
      SyncStatus.synced => (
          Icons.cloud_done_outlined,
          colorScheme.secondaryContainer.withValues(alpha: 0.6),
          colorScheme.onSecondaryContainer,
          'Synced',
        ),
      SyncStatus.pending => (
          Icons.schedule_rounded,
          colorScheme.tertiaryContainer,
          colorScheme.onTertiaryContainer,
          'Pending',
        ),
      SyncStatus.failed => (
          Icons.error_outline_rounded,
          colorScheme.errorContainer,
          colorScheme.onErrorContainer,
          'Failed',
        ),
    };

    if (compact && status == SyncStatus.synced) {
      return Tooltip(
        message: label,
        child: Icon(icon, size: 16, color: fg.withValues(alpha: 0.7)),
      );
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: fg),
          const SizedBox(width: 4),
          Text(
            label,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: fg,
                  fontWeight: FontWeight.w600,
                ),
          ),
        ],
      ),
    );
  }
}
