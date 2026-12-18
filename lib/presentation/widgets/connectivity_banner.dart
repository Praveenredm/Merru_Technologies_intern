import 'package:material_ui/material_ui.dart';

/// Top status banner surfacing offline state, pending queue count, and sync failures.
class ConnectivityBanner extends StatelessWidget {
  const ConnectivityBanner({
    super.key,
    required this.isOnline,
    required this.pendingCount,
    required this.failedCount,
    required this.isSyncing,
    required this.onSyncPressed,
    required this.onRetryFailedPressed,
  });

  final bool isOnline;
  final int pendingCount;
  final int failedCount;
  final bool isSyncing;
  final VoidCallback onSyncPressed;
  final VoidCallback onRetryFailedPressed;

  @override
  Widget build(BuildContext context) {
    if (isOnline && pendingCount == 0 && failedCount == 0 && !isSyncing) {
      return const SizedBox.shrink();
    }

    final colorScheme = Theme.of(context).colorScheme;
    final hasFailures = failedCount > 0;

    final Color bgColor;
    final Color fgColor;
    final IconData icon;
    final String message;

    if (!isOnline) {
      bgColor = colorScheme.surfaceContainerHighest;
      fgColor = colorScheme.onSurfaceVariant;
      icon = Icons.wifi_off_rounded;
      message = pendingCount > 0
          ? 'Offline • $pendingCount change${pendingCount == 1 ? '' : 's'} queued'
          : 'Offline mode • Showing local contacts';
    } else if (isSyncing) {
      bgColor = colorScheme.primaryContainer;
      fgColor = colorScheme.onPrimaryContainer;
      icon = Icons.sync_rounded;
      message = 'Syncing $pendingCount pending change${pendingCount == 1 ? '' : 's'}...';
    } else if (hasFailures) {
      bgColor = colorScheme.errorContainer;
      fgColor = colorScheme.onErrorContainer;
      icon = Icons.sync_problem_rounded;
      message = '$failedCount change${failedCount == 1 ? '' : 's'} failed to sync';
    } else {
      bgColor = colorScheme.tertiaryContainer;
      fgColor = colorScheme.onTertiaryContainer;
      icon = Icons.cloud_upload_outlined;
      message = '$pendingCount pending change${pendingCount == 1 ? '' : 's'}';
    }

    return Material(
      color: bgColor,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Row(
          children: [
            Icon(icon, size: 18, color: fgColor),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                message,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: fgColor,
                      fontWeight: FontWeight.w500,
                    ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (isOnline && !isSyncing && hasFailures)
              TextButton(
                onPressed: onRetryFailedPressed,
                style: TextButton.styleFrom(
                  foregroundColor: fgColor,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  minimumSize: const Size(0, 32),
                ),
                child: const Text('Retry'),
              )
            else if (isOnline && !isSyncing && pendingCount > 0)
              TextButton(
                onPressed: onSyncPressed,
                style: TextButton.styleFrom(
                  foregroundColor: fgColor,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  minimumSize: const Size(0, 32),
                ),
                child: const Text('Sync now'),
              ),
          ],
        ),
      ),
    );
  }
}
