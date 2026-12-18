import 'package:material_ui/material_ui.dart';

/// Initial full-screen loading indicator.
class ContactsLoadingView extends StatelessWidget {
  const ContactsLoadingView({super.key});

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Padding(
        padding: EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(),
            SizedBox(height: 16),
            Text('Loading contacts...'),
          ],
        ),
      ),
    );
  }
}

/// Empty state view supporting offline-first-run, search-no-results, and general empty.
class ContactsEmptyView extends StatelessWidget {
  const ContactsEmptyView({
    super.key,
    required this.isSearch,
    required this.isOffline,
    this.onRetry,
    this.onClearSearch,
  });

  final bool isSearch;
  final bool isOffline;
  final VoidCallback? onRetry;
  final VoidCallback? onClearSearch;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    final IconData icon;
    final String title;
    final String subtitle;

    if (isSearch) {
      icon = Icons.search_off_rounded;
      title = 'No matching contacts';
      subtitle = isOffline
          ? 'No cached contacts matched your search while offline.'
          : 'Try a different name, email, or phone number.';
    } else if (isOffline) {
      icon = Icons.cloud_off_rounded;
      title = 'No cached contacts yet';
      subtitle =
          'You are offline and have no locally saved contacts. Connect to the internet to fetch contacts, or tap + to add one offline.';
    } else {
      icon = Icons.contacts_outlined;
      title = 'No contacts found';
      subtitle = 'Tap + to create your first contact.';
    }

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 64, color: colorScheme.outline),
            const SizedBox(height: 16),
            Text(
              title,
              style: textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w600),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              subtitle,
              style: textTheme.bodyMedium?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
            ),
            if (isSearch && onClearSearch != null) ...[
              const SizedBox(height: 20),
              OutlinedButton.icon(
                onPressed: onClearSearch,
                icon: const Icon(Icons.clear_rounded),
                label: const Text('Clear search'),
              ),
            ] else if (onRetry != null) ...[
              const SizedBox(height: 20),
              FilledButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('Retry'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Full-screen error state with retry action.
class ContactsErrorView extends StatelessWidget {
  const ContactsErrorView({
    super.key,
    required this.message,
    required this.onRetry,
  });

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.error_outline_rounded, size: 64, color: colorScheme.error),
            const SizedBox(height: 16),
            Text(
              'Unable to load contacts',
              style: textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w600),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              message,
              style: textTheme.bodyMedium?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Retry'),
            ),
          ],
        ),
      ),
    );
  }
}
