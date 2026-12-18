import '../../domain/entities/contact.dart';

/// Data-layer model with JSON (DummyJSON) and SQLite map serialization.
class ContactModel {
  const ContactModel._();

  /// Parses a user object from `https://dummyjson.com/users`.
  static Contact fromRemoteJson(Map<String, dynamic> json) {
    final serverId = (json['id'] as num?)?.toInt();
    final company = json['company'];
    final address = json['address'];

    return Contact(
      localId: serverId != null ? 'remote_$serverId' : 'remote_unknown',
      serverId: serverId,
      firstName: (json['firstName'] as String?) ?? '',
      lastName: (json['lastName'] as String?) ?? '',
      email: (json['email'] as String?) ?? '',
      phone: (json['phone'] as String?) ?? '',
      image: json['image'] as String?,
      username: json['username'] as String?,
      companyName:
          company is Map<String, dynamic> ? company['name'] as String? : null,
      jobTitle:
          company is Map<String, dynamic> ? company['title'] as String? : null,
      city: address is Map<String, dynamic> ? address['city'] as String? : null,
      syncStatus: SyncStatus.synced,
      isDeleted: false,
      updatedAt: DateTime.now().toUtc(),
    );
  }

  /// Serializes fields for DummyJSON create/update endpoints.
  static Map<String, dynamic> toRemoteJson(Contact contact) {
    return <String, dynamic>{
      'firstName': contact.firstName,
      'lastName': contact.lastName,
      'email': contact.email,
      'phone': contact.phone,
      if (contact.username != null && contact.username!.isNotEmpty)
        'username': contact.username,
      if (contact.image != null && contact.image!.isNotEmpty)
        'image': contact.image,
      if (contact.companyName != null || contact.jobTitle != null)
        'company': <String, dynamic>{
          if (contact.companyName != null) 'name': contact.companyName,
          if (contact.jobTitle != null) 'title': contact.jobTitle,
        },
      if (contact.city != null && contact.city!.isNotEmpty)
        'address': <String, dynamic>{'city': contact.city},
    };
  }

  /// Parses a SQLite row into a [Contact] entity.
  static Contact fromDbMap(Map<String, dynamic> map) {
    return Contact(
      localId: map['local_id'] as String,
      serverId: (map['server_id'] as num?)?.toInt(),
      firstName: (map['first_name'] as String?) ?? '',
      lastName: (map['last_name'] as String?) ?? '',
      email: (map['email'] as String?) ?? '',
      phone: (map['phone'] as String?) ?? '',
      image: map['image'] as String?,
      username: map['username'] as String?,
      companyName: map['company_name'] as String?,
      jobTitle: map['job_title'] as String?,
      city: map['city'] as String?,
      syncStatus: SyncStatus.fromString(map['sync_status'] as String?),
      isDeleted: (map['is_deleted'] as int? ?? 0) == 1,
      syncError: map['sync_error'] as String?,
      updatedAt: DateTime.tryParse(map['updated_at'] as String? ?? '') ??
          DateTime.now().toUtc(),
    );
  }

  /// Converts a [Contact] entity into a SQLite row map.
  static Map<String, dynamic> toDbMap(Contact contact) {
    return <String, dynamic>{
      'local_id': contact.localId,
      'server_id': contact.serverId,
      'first_name': contact.firstName,
      'last_name': contact.lastName,
      'email': contact.email,
      'phone': contact.phone,
      'image': contact.image,
      'username': contact.username,
      'company_name': contact.companyName,
      'job_title': contact.jobTitle,
      'city': contact.city,
      'sync_status': contact.syncStatus.name,
      'is_deleted': contact.isDeleted ? 1 : 0,
      'sync_error': contact.syncError,
      'updated_at': contact.updatedAt.toUtc().toIso8601String(),
    };
  }
}
