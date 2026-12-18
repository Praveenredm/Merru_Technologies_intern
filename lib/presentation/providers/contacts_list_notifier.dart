import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants/api_constants.dart';
import '../../core/error/failures.dart';
import '../../domain/entities/contact.dart';
import '../../domain/repositories/contacts_repository.dart';
import 'core_providers.dart';

enum ContactsListStatus {
  initialLoading,
  loaded,
  empty,
  error,
}

class ContactsListState extends Equatable {
  const ContactsListState({
    this.status = ContactsListStatus.initialLoading,
    this.contacts = const [],
    this.hasMore = true,
    this.isLoadingMore = false,
    this.isRefreshing = false,
    this.searchQuery = '',
    this.isSearching = false,
    this.errorMessage,
    this.paginationError,
    this.isFromCache = false,
    this.pendingSyncCount = 0,
    this.failedSyncCount = 0,
    this.isSyncing = false,
  });

  final ContactsListStatus status;
  final List<Contact> contacts;
  final bool hasMore;
  final bool isLoadingMore;
  final bool isRefreshing;
  final String searchQuery;
  final bool isSearching;
  final String? errorMessage;
  final String? paginationError;
  final bool isFromCache;
  final int pendingSyncCount;
  final int failedSyncCount;
  final bool isSyncing;

  bool get isInSearchMode => searchQuery.trim().isNotEmpty;

  ContactsListState copyWith({
    ContactsListStatus? status,
    List<Contact>? contacts,
    bool? hasMore,
    bool? isLoadingMore,
    bool? isRefreshing,
    String? searchQuery,
    bool? isSearching,
    String? errorMessage,
    bool clearErrorMessage = false,
    String? paginationError,
    bool clearPaginationError = false,
    bool? isFromCache,
    int? pendingSyncCount,
    int? failedSyncCount,
    bool? isSyncing,
  }) {
    return ContactsListState(
      status: status ?? this.status,
      contacts: contacts ?? this.contacts,
      hasMore: hasMore ?? this.hasMore,
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      isRefreshing: isRefreshing ?? this.isRefreshing,
      searchQuery: searchQuery ?? this.searchQuery,
      isSearching: isSearching ?? this.isSearching,
      errorMessage:
          clearErrorMessage ? null : (errorMessage ?? this.errorMessage),
      paginationError: clearPaginationError
          ? null
          : (paginationError ?? this.paginationError),
      isFromCache: isFromCache ?? this.isFromCache,
      pendingSyncCount: pendingSyncCount ?? this.pendingSyncCount,
      failedSyncCount: failedSyncCount ?? this.failedSyncCount,
      isSyncing: isSyncing ?? this.isSyncing,
    );
  }

  @override
  List<Object?> get props => [
        status,
        contacts,
        hasMore,
        isLoadingMore,
        isRefreshing,
        searchQuery,
        isSearching,
        errorMessage,
        paginationError,
        isFromCache,
        pendingSyncCount,
        failedSyncCount,
        isSyncing,
      ];
}

class ContactsListNotifier extends StateNotifier<ContactsListState> {
  ContactsListNotifier(
    this._repository, {
    this.debounceDuration = const Duration(milliseconds: 350),
  }) : super(const ContactsListState()) {
    _changesSub = _repository.onContactsChanged.listen((_) {
      _reloadCurrentViewFromLocal();
    });
    loadInitial();
  }

  final ContactsRepository _repository;
  final Duration debounceDuration;

  StreamSubscription<void>? _changesSub;
  Timer? _searchDebounce;
  int _searchSequence = 0;

  Future<void> loadInitial({bool forceRefresh = false}) async {
    state = state.copyWith(
      status: state.contacts.isEmpty
          ? ContactsListStatus.initialLoading
          : state.status,
      isRefreshing: forceRefresh,
      clearErrorMessage: true,
      clearPaginationError: true,
    );

    final result = await _repository.getContactsPage(
      limit: ApiConstants.defaultPageSize,
      skip: 0,
      forceRefresh: forceRefresh,
    );
    final queueCount = await _repository.getPendingSyncCount();

    result.when(
      success: (page) {
        final failedCount = page.contacts
            .where((c) => c.syncStatus == SyncStatus.failed)
            .length;
        state = state.copyWith(
          status: page.contacts.isEmpty
              ? ContactsListStatus.empty
              : ContactsListStatus.loaded,
          contacts: page.contacts,
          hasMore: page.hasMore,
          isRefreshing: false,
          isFromCache: page.isFromCache,
          paginationError: page.warningMessage,
          pendingSyncCount: queueCount,
          failedSyncCount: failedCount,
          clearErrorMessage: true,
        );
      },
      failure: (failure) {
        state = state.copyWith(
          status: state.contacts.isEmpty
              ? ContactsListStatus.error
              : ContactsListStatus.loaded,
          isRefreshing: false,
          errorMessage: failure.message,
          pendingSyncCount: queueCount,
        );
      },
    );
  }

  Future<void> loadNextPage() async {
    if (state.isLoadingMore ||
        !state.hasMore ||
        state.isInSearchMode ||
        state.status == ContactsListStatus.initialLoading) {
      return;
    }

    state = state.copyWith(
      isLoadingMore: true,
      clearPaginationError: true,
    );

    final skip = state.contacts.length;
    final result = await _repository.getContactsPage(
      limit: ApiConstants.defaultPageSize,
      skip: skip,
    );

    result.when(
      success: (page) {
        final existingIds = state.contacts.map((c) => c.localId).toSet();
        final merged = [
          ...state.contacts,
          ...page.contacts.where((c) => !existingIds.contains(c.localId)),
        ];
        state = state.copyWith(
          status: merged.isEmpty
              ? ContactsListStatus.empty
              : ContactsListStatus.loaded,
          contacts: merged,
          hasMore: page.hasMore && page.contacts.isNotEmpty,
          isLoadingMore: false,
          isFromCache: page.isFromCache,
          paginationError: page.warningMessage,
        );
      },
      failure: (failure) {
        state = state.copyWith(
          isLoadingMore: false,
          paginationError: failure.message,
        );
      },
    );
  }

  Future<void> refresh() => loadInitial(forceRefresh: true);

  void onSearchQueryChanged(String query) {
    state = state.copyWith(searchQuery: query);
    _searchDebounce?.cancel();

    if (query.trim().isEmpty) {
      _searchSequence++;
      _repository.cancelOngoingSearch();
      state = state.copyWith(isSearching: false);
      loadInitial();
      return;
    }

    state = state.copyWith(isSearching: true);
    final seq = ++_searchSequence;

    _searchDebounce = Timer(debounceDuration, () async {
      final result = await _repository.searchContacts(query);
      if (seq != _searchSequence) {
        // Stale response — a newer query was already issued.
        return;
      }

      result.when(
        success: (contacts) {
          state = state.copyWith(
            status: contacts.isEmpty
                ? ContactsListStatus.empty
                : ContactsListStatus.loaded,
            contacts: contacts,
            hasMore: false,
            isSearching: false,
            clearErrorMessage: true,
          );
        },
        failure: (failure) {
          if (failure is CancelledFailure) return;
          state = state.copyWith(
            status: ContactsListStatus.error,
            isSearching: false,
            errorMessage: failure.message,
          );
        },
      );
    });
  }

  Future<void> deleteContact(String localId) async {
    // Optimistic removal from UI immediately.
    final updatedList =
        state.contacts.where((c) => c.localId != localId).toList();
    state = state.copyWith(
      contacts: updatedList,
      status: updatedList.isEmpty
          ? ContactsListStatus.empty
          : ContactsListStatus.loaded,
    );

    await _repository.deleteContact(localId);
    final queueCount = await _repository.getPendingSyncCount();
    state = state.copyWith(pendingSyncCount: queueCount);
  }

  Future<void> syncNow({bool retryFailed = false}) async {
    if (state.isSyncing) return;
    state = state.copyWith(isSyncing: true);

    final result = retryFailed
        ? await _repository.retryFailedOperations()
        : await _repository.syncPendingOperations();

    final queueCount = await _repository.getPendingSyncCount();
    result.when(
      success: (summary) {
        state = state.copyWith(
          isSyncing: false,
          pendingSyncCount: summary.pendingCount,
          failedSyncCount: summary.failedCount,
        );
      },
      failure: (_) {
        state = state.copyWith(
          isSyncing: false,
          pendingSyncCount: queueCount,
        );
      },
    );
    await _reloadCurrentViewFromLocal();
  }

  Future<void> _reloadCurrentViewFromLocal() async {
    final queueCount = await _repository.getPendingSyncCount();
    if (state.isInSearchMode) {
      final result = await _repository.searchContacts(state.searchQuery);
      result.when(
        success: (contacts) {
          state = state.copyWith(
            contacts: contacts,
            status: contacts.isEmpty
                ? ContactsListStatus.empty
                : ContactsListStatus.loaded,
            pendingSyncCount: queueCount,
          );
        },
        failure: (_) {},
      );
      return;
    }

    final currentLimit = state.contacts.length > ApiConstants.defaultPageSize
        ? state.contacts.length
        : ApiConstants.defaultPageSize;
    final result = await _repository.getContactsPage(
      limit: currentLimit,
      skip: 0,
      forceRefresh: false,
    );
    result.when(
      success: (page) {
        final failedCount = page.contacts
            .where((c) => c.syncStatus == SyncStatus.failed)
            .length;
        state = state.copyWith(
          contacts: page.contacts,
          status: page.contacts.isEmpty
              ? ContactsListStatus.empty
              : ContactsListStatus.loaded,
          hasMore: page.hasMore,
          pendingSyncCount: queueCount,
          failedSyncCount: failedCount,
        );
      },
      failure: (_) {
        state = state.copyWith(pendingSyncCount: queueCount);
      },
    );
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _changesSub?.cancel();
    super.dispose();
  }
}

final contactsListNotifierProvider =
    StateNotifierProvider<ContactsListNotifier, ContactsListState>((ref) {
  return ContactsListNotifier(ref.watch(contactsRepositoryProvider));
});
