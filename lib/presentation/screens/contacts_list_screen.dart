import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/theme_provider.dart';
import '../providers/contacts_list_notifier.dart';
import '../providers/core_providers.dart';
import '../widgets/connectivity_banner.dart';
import '../widgets/contact_list_tile.dart';
import '../widgets/state_views.dart';

class ContactsListScreen extends ConsumerStatefulWidget {
  const ContactsListScreen({super.key});

  @override
  ConsumerState<ContactsListScreen> createState() => _ContactsListScreenState();
}

class _ContactsListScreenState extends ConsumerState<ContactsListScreen> {
  final ScrollController _scrollController = ScrollController();
  final TextEditingController _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    final maxScroll = _scrollController.position.maxScrollExtent;
    final current = _scrollController.position.pixels;
    if (current >= maxScroll - 200) {
      ref.read(contactsListNotifierProvider.notifier).loadNextPage();
    }
  }

  @override
  void dispose() {
    _scrollController
      ..removeListener(_onScroll)
      ..dispose();
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(contactsListNotifierProvider);
    final notifier = ref.read(contactsListNotifierProvider.notifier);
    final isOnlineAsync = ref.watch(connectivityStreamProvider);
    final isOnline = isOnlineAsync.valueOrNull ?? true;
    final brightness = Theme.of(context).brightness;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Contacts'),
        actions: [
          IconButton(
            tooltip: brightness == Brightness.dark
                ? 'Switch to light theme'
                : 'Switch to dark theme',
            icon: Icon(
              brightness == Brightness.dark
                  ? Icons.light_mode_outlined
                  : Icons.dark_mode_outlined,
            ),
            onPressed: () {
              ref
                  .read(themeNotifierProvider.notifier)
                  .toggleTheme(brightness);
            },
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            ConnectivityBanner(
              isOnline: isOnline,
              pendingCount: state.pendingSyncCount,
              failedCount: state.failedSyncCount,
              isSyncing: state.isSyncing,
              onSyncPressed: () => notifier.syncNow(),
              onRetryFailedPressed: () => notifier.syncNow(retryFailed: true),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
              child: TextField(
                controller: _searchController,
                onChanged: notifier.onSearchQueryChanged,
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  hintText: 'Search by name, email, or phone...',
                  prefixIcon: const Icon(Icons.search_rounded),
                  suffixIcon: state.isSearching
                      ? const Padding(
                          padding: EdgeInsets.all(12),
                          child: SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                        )
                      : (_searchController.text.isNotEmpty
                          ? IconButton(
                              tooltip: 'Clear search',
                              icon: const Icon(Icons.clear_rounded),
                              onPressed: () {
                                _searchController.clear();
                                notifier.onSearchQueryChanged('');
                              },
                            )
                          : null),
                ),
              ),
            ),
            Expanded(
              child: _buildBody(state, notifier, isOnline),
            ),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => context.push('/contacts/new'),
        icon: const Icon(Icons.person_add_alt_1_rounded),
        label: const Text('Add'),
      ),
    );
  }

  Widget _buildBody(
    ContactsListState state,
    ContactsListNotifier notifier,
    bool isOnline,
  ) {
    switch (state.status) {
      case ContactsListStatus.initialLoading:
        return const ContactsLoadingView();

      case ContactsListStatus.error:
        return ContactsErrorView(
          message: state.errorMessage ?? 'Something went wrong.',
          onRetry: () => notifier.loadInitial(forceRefresh: true),
        );

      case ContactsListStatus.empty:
        return RefreshIndicator(
          onRefresh: notifier.refresh,
          child: LayoutBuilder(
            builder: (context, constraints) => SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: constraints.maxHeight),
                child: ContactsEmptyView(
                  isSearch: state.isInSearchMode,
                  isOffline: !isOnline,
                  onRetry: () => notifier.loadInitial(forceRefresh: true),
                  onClearSearch: () {
                    _searchController.clear();
                    notifier.onSearchQueryChanged('');
                  },
                ),
              ),
            ),
          ),
        );

      case ContactsListStatus.loaded:
        final showFooter = state.isLoadingMore || state.paginationError != null;
        return RefreshIndicator(
          onRefresh: notifier.refresh,
          child: ListView.builder(
            controller: _scrollController,
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.only(top: 4, bottom: 88),
            itemCount: state.contacts.length + (showFooter ? 1 : 0),
            itemBuilder: (context, index) {
              if (index >= state.contacts.length) {
                return _PaginationFooter(
                  isLoading: state.isLoadingMore,
                  errorMessage: state.paginationError,
                  onRetry: notifier.loadNextPage,
                );
              }

              final contact = state.contacts[index];
              return ContactListTile(
                contact: contact,
                onTap: () => context.push(
                  '/contacts/${Uri.encodeComponent(contact.localId)}',
                ),
              );
            },
          ),
        );
    }
  }
}

class _PaginationFooter extends StatelessWidget {
  const _PaginationFooter({
    required this.isLoading,
    this.errorMessage,
    required this.onRetry,
  });

  final bool isLoading;
  final String? errorMessage;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    if (isLoading) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 20),
        child: Center(
          child: SizedBox(
            width: 26,
            height: 26,
            child: CircularProgressIndicator(strokeWidth: 2.5),
          ),
        ),
      );
    }

    if (errorMessage != null) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Flexible(
              child: Text(
                errorMessage!,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.error,
                    ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 8),
            TextButton(
              onPressed: onRetry,
              child: const Text('Retry'),
            ),
          ],
        ),
      );
    }

    return const SizedBox.shrink();
  }
}
