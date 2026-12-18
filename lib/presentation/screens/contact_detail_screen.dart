import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../domain/entities/contact.dart';
import '../providers/contact_detail_notifier.dart';
import '../widgets/contact_avatar.dart';
import '../widgets/sync_status_badge.dart';

class ContactDetailScreen extends ConsumerWidget {
  const ContactDetailScreen({
    super.key,
    required this.localId,
  });

  final String localId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(contactDetailNotifierProvider(localId));
    final notifier = ref.read(contactDetailNotifierProvider(localId).notifier);
    final contact = state.contact;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Contact Details'),
        actions: [
          if (contact != null) ...[
            IconButton(
              tooltip: 'Edit contact',
              icon: const Icon(Icons.edit_outlined),
              onPressed: () => context.push(
                '/contacts/${Uri.encodeComponent(contact.localId)}/edit',
                extra: contact,
              ),
            ),
            IconButton(
              tooltip: 'Delete contact',
              icon: Icon(
                Icons.delete_outline_rounded,
                color: Theme.of(context).colorScheme.error,
              ),
              onPressed: state.isDeleting
                  ? null
                  : () => _confirmAndDelete(context, notifier, contact),
            ),
          ],
        ],
      ),
      body: SafeArea(
        child: _buildBody(context, state, notifier),
      ),
    );
  }

  Widget _buildBody(
    BuildContext context,
    ContactDetailState state,
    ContactDetailNotifier notifier,
  ) {
    if (state.isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    final contact = state.contact;
    if (contact == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(state.errorMessage ?? 'Contact not found.'),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: notifier.load,
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    }

    final textTheme = Theme.of(context).textTheme;
    final colorScheme = Theme.of(context).colorScheme;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          ContactAvatar(
            initials: contact.initials,
            imageUrl: contact.image,
            radius: 44,
          ),
          const SizedBox(height: 16),
          Text(
            contact.fullName,
            style: textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.bold,
            ),
            textAlign: TextAlign.center,
          ),
          if (contact.jobTitle != null && contact.jobTitle!.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              contact.jobTitle!,
              style: textTheme.bodyMedium?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
            ),
          ],
          const SizedBox(height: 12),
          SyncStatusBadge(status: contact.syncStatus, compact: false),
          if (contact.syncStatus == SyncStatus.failed &&
              contact.syncError != null) ...[
            const SizedBox(height: 10),
            Card(
              color: colorScheme.errorContainer,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    Icon(
                      Icons.warning_amber_rounded,
                      color: colorScheme.onErrorContainer,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        contact.syncError!,
                        style: textTheme.bodySmall?.copyWith(
                          color: colorScheme.onErrorContainer,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: notifier.retrySync,
                      child: const Text('Retry'),
                    ),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: 24),
          Card(
            child: Column(
              children: [
                _InfoTile(
                  icon: Icons.email_outlined,
                  label: 'Email',
                  value: contact.email,
                ),
                const Divider(height: 1),
                _InfoTile(
                  icon: Icons.phone_outlined,
                  label: 'Phone',
                  value: contact.phone,
                ),
                if (contact.username != null &&
                    contact.username!.isNotEmpty) ...[
                  const Divider(height: 1),
                  _InfoTile(
                    icon: Icons.alternate_email_rounded,
                    label: 'Username',
                    value: contact.username!,
                  ),
                ],
                if (contact.companyName != null &&
                    contact.companyName!.isNotEmpty) ...[
                  const Divider(height: 1),
                  _InfoTile(
                    icon: Icons.business_outlined,
                    label: 'Company',
                    value: contact.companyName!,
                  ),
                ],
                if (contact.city != null && contact.city!.isNotEmpty) ...[
                  const Divider(height: 1),
                  _InfoTile(
                    icon: Icons.location_on_outlined,
                    label: 'City',
                    value: contact.city!,
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmAndDelete(
    BuildContext context,
    ContactDetailNotifier notifier,
    Contact contact,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete contact?'),
        content: Text(
          'Are you sure you want to delete "${contact.fullName}"? '
          'This will remove it immediately and queue the deletion for sync.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(dialogContext).colorScheme.error,
              foregroundColor: Theme.of(dialogContext).colorScheme.onError,
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed == true && context.mounted) {
      final deleted = await notifier.deleteContact();
      if (deleted && context.mounted) {
        context.pop();
      }
    }
  }
}

class _InfoTile extends StatelessWidget {
  const _InfoTile({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final displayValue = value.trim().isNotEmpty ? value.trim() : 'Not provided';
    return ListTile(
      leading: Icon(icon),
      title: Text(
        label,
        style: Theme.of(context).textTheme.labelMedium?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
      ),
      subtitle: Text(
        displayValue,
        style: Theme.of(context).textTheme.bodyLarge,
      ),
    );
  }
}
