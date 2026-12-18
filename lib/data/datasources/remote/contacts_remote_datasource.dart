import 'package:dio/dio.dart';

import '../../../core/constants/api_constants.dart';
import '../../../core/error/failures.dart';
import '../../../core/network/dio_client.dart';
import '../../../domain/entities/contact.dart';
import '../../models/contact_model.dart';

/// Response wrapper for a remote paginated users fetch.
class RemoteContactsPage {
  const RemoteContactsPage({
    required this.contacts,
    required this.total,
  });

  final List<Contact> contacts;
  final int total;
}

/// Contract for DummyJSON remote API calls.
abstract interface class ContactsRemoteDataSource {
  Future<RemoteContactsPage> fetchContacts({
    required int limit,
    required int skip,
  });

  Future<List<Contact>> searchContacts(
    String query, {
    CancelToken? cancelToken,
  });

  Future<Contact> fetchContactById(int serverId);

  Future<int> createContact(Map<String, dynamic> payload);

  Future<void> updateContact(int serverId, Map<String, dynamic> payload);

  Future<void> deleteContact(int serverId);
}

/// Dio-based implementation of [ContactsRemoteDataSource] for DummyJSON.
class ContactsRemoteDataSourceImpl implements ContactsRemoteDataSource {
  ContactsRemoteDataSourceImpl(this._dioClient);

  final DioClient _dioClient;

  Dio get _dio => _dioClient.dio;

  @override
  Future<RemoteContactsPage> fetchContacts({
    required int limit,
    required int skip,
  }) async {
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        ApiConstants.usersEndpoint,
        queryParameters: <String, dynamic>{
          'limit': limit,
          'skip': skip,
        },
      );
      final data = response.data;
      if (data == null || data['users'] is! List) {
        throw const ServerFailure('Malformed users response from server.');
      }
      final rawList = data['users'] as List<dynamic>;
      final contacts = rawList
          .whereType<Map<String, dynamic>>()
          .map(ContactModel.fromRemoteJson)
          .toList();
      final total = (data['total'] as num?)?.toInt() ?? contacts.length;
      return RemoteContactsPage(contacts: contacts, total: total);
    } on DioException catch (e) {
      throw DioClient.mapDioException(e);
    }
  }

  @override
  Future<List<Contact>> searchContacts(
    String query, {
    CancelToken? cancelToken,
  }) async {
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        ApiConstants.searchUsersEndpoint,
        queryParameters: <String, dynamic>{'q': query},
        cancelToken: cancelToken,
      );
      final data = response.data;
      if (data == null || data['users'] is! List) {
        throw const ServerFailure('Malformed search response from server.');
      }
      final rawList = data['users'] as List<dynamic>;
      return rawList
          .whereType<Map<String, dynamic>>()
          .map(ContactModel.fromRemoteJson)
          .toList();
    } on DioException catch (e) {
      throw DioClient.mapDioException(e);
    }
  }

  @override
  Future<Contact> fetchContactById(int serverId) async {
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        '${ApiConstants.usersEndpoint}/$serverId',
      );
      final data = response.data;
      if (data == null) {
        throw const ServerFailure('Empty user detail response from server.');
      }
      return ContactModel.fromRemoteJson(data);
    } on DioException catch (e) {
      throw DioClient.mapDioException(e);
    }
  }

  @override
  Future<int> createContact(Map<String, dynamic> payload) async {
    try {
      final response = await _dio.post<Map<String, dynamic>>(
        ApiConstants.addUserEndpoint,
        data: payload,
      );
      final data = response.data;
      if (data == null || data['id'] == null) {
        throw const ServerFailure('Server did not return an ID on create.');
      }
      return (data['id'] as num).toInt();
    } on DioException catch (e) {
      throw DioClient.mapDioException(e);
    }
  }

  @override
  Future<void> updateContact(
    int serverId,
    Map<String, dynamic> payload,
  ) async {
    try {
      await _dio.put<Map<String, dynamic>>(
        '${ApiConstants.usersEndpoint}/$serverId',
        data: payload,
      );
    } on DioException catch (e) {
      throw DioClient.mapDioException(e);
    }
  }

  @override
  Future<void> deleteContact(int serverId) async {
    try {
      await _dio.delete<Map<String, dynamic>>(
        '${ApiConstants.usersEndpoint}/$serverId',
      );
    } on DioException catch (e) {
      throw DioClient.mapDioException(e);
    }
  }
}
