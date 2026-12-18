/// API configuration constants for DummyJSON Users endpoint.
class ApiConstants {
  const ApiConstants._();

  static const String baseUrl = 'https://dummyjson.com';
  static const String usersEndpoint = '/users';
  static const String searchUsersEndpoint = '/users/search';
  static const String addUserEndpoint = '/users/add';

  static const int defaultPageSize = 20;
  static const Duration connectTimeout = Duration(seconds: 10);
  static const Duration receiveTimeout = Duration(seconds: 10);
  static const Duration sendTimeout = Duration(seconds: 10);
}
