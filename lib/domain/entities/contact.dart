import 'package:equatable/equatable.dart';

/// Per-row synchronization state persisted in the local database.
enum SyncStatus {
  synced,
  pending,
  failed;

  String get label => switch (this) {
        SyncStatus.synced => 'Synced',
        SyncStatus.pending => 'Pending sync',
        SyncStatus.failed => 'Sync failed',
      };

  static SyncStatus fromString(String? value) {
    return switch (value) {
      'pending' => SyncStatus.pending,
      'failed' => SyncStatus.failed,
      _ => SyncStatus.synced,
    };
  }
}

/// Immutable domain entity representing a contact.
class Contact extends Equatable {
  const Contact({
    required this.localId,
    this.serverId,
    required this.firstName,
    required this.lastName,
    required this.email,
    required this.phone,
    this.image,
    this.username,
    this.companyName,
    this.jobTitle,
    this.city,
    this.syncStatus = SyncStatus.synced,
    this.isDeleted = false,
    this.syncError,
    required this.updatedAt,
  });

  final String localId;
  final int? serverId;
  final String firstName;
  final String lastName;
  final String email;
  final String phone;
  final String? image;
  final String? username;
  final String? companyName;
  final String? jobTitle;
  final String? city;
  final SyncStatus syncStatus;
  final bool isDeleted;
  final String? syncError;
  final DateTime updatedAt;

  String get fullName {
    final combined = '${firstName.trim()} ${lastName.trim()}'.trim();
    return combined.isEmpty ? 'Unnamed Contact' : combined;
  }

  String get initials {
    final f = firstName.trim();
    final l = lastName.trim();
    final firstInitial =
        f.isNotEmpty ? String.fromCharCode(f.runes.first).toUpperCase() : '';
    final lastInitial =
        l.isNotEmpty ? String.fromCharCode(l.runes.first).toUpperCase() : '';
    final combined = '$firstInitial$lastInitial';
    return combined.isEmpty ? '?' : combined;
  }

  Contact copyWith({
    String? localId,
    int? serverId,
    bool clearServerId = false,
    String? firstName,
    String? lastName,
    String? email,
    String? phone,
    String? image,
    String? username,
    String? companyName,
    String? jobTitle,
    String? city,
    SyncStatus? syncStatus,
    bool? isDeleted,
    String? syncError,
    bool clearSyncError = false,
    DateTime? updatedAt,
  }) {
    return Contact(
      localId: localId ?? this.localId,
      serverId: clearServerId ? null : (serverId ?? this.serverId),
      firstName: firstName ?? this.firstName,
      lastName: lastName ?? this.lastName,
      email: email ?? this.email,
      phone: phone ?? this.phone,
      image: image ?? this.image,
      username: username ?? this.username,
      companyName: companyName ?? this.companyName,
      jobTitle: jobTitle ?? this.jobTitle,
      city: city ?? this.city,
      syncStatus: syncStatus ?? this.syncStatus,
      isDeleted: isDeleted ?? this.isDeleted,
      syncError: clearSyncError ? null : (syncError ?? this.syncError),
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  @override
  List<Object?> get props => [
        localId,
        serverId,
        firstName,
        lastName,
        email,
        phone,
        image,
        username,
        companyName,
        jobTitle,
        city,
        syncStatus,
        isDeleted,
        syncError,
        updatedAt,
      ];
}
