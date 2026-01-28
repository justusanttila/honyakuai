import 'package:dio/dio.dart';
import 'package:logger/logger.dart';
import 'package:retry/retry.dart';

/// HTTP client service with logging and retry capabilities
class HttpClientService {
  late final Dio _dio;
  late final Logger _logger;

  HttpClientService() {
    _logger = Logger(
      printer: PrettyPrinter(
        methodCount: 2,
        errorMethodCount: 8,
        lineLength: 120,
        colors: true,
        printEmojis: true,
        printTime: true,
      ),
    );

    _dio = Dio(BaseOptions(
      connectTimeout: const Duration(seconds: 30),
      receiveTimeout: const Duration(seconds: 30),
      sendTimeout: const Duration(seconds: 30),
      headers: {
        'Content-Type': 'application/json',
        'Accept': 'application/json',
      },
    ));

    // Add interceptors
    _dio.interceptors.addAll([
      _LoggingInterceptor(_logger),
      _RetryInterceptor(_logger),
    ]);
  }

  /// Get the Dio instance for direct access if needed
  Dio get dio => _dio;

  /// GET request with retry logic
  Future<Response<T>> get<T>(
    String path, {
    Map<String, dynamic>? queryParameters,
    Options? options,
    CancelToken? cancelToken,
    ProgressCallback? onReceiveProgress,
  }) async {
    return _withRetry(() => _dio.get<T>(
      path,
      queryParameters: queryParameters,
      options: options,
      cancelToken: cancelToken,
      onReceiveProgress: onReceiveProgress,
    ));
  }

  /// POST request with retry logic
  Future<Response<T>> post<T>(
    String path, {
    dynamic data,
    Map<String, dynamic>? queryParameters,
    Options? options,
    CancelToken? cancelToken,
    ProgressCallback? onSendProgress,
    ProgressCallback? onReceiveProgress,
  }) async {
    return _withRetry(() => _dio.post<T>(
      path,
      data: data,
      queryParameters: queryParameters,
      options: options,
      cancelToken: cancelToken,
      onSendProgress: onSendProgress,
      onReceiveProgress: onReceiveProgress,
    ));
  }

  /// PUT request with retry logic
  Future<Response<T>> put<T>(
    String path, {
    dynamic data,
    Map<String, dynamic>? queryParameters,
    Options? options,
    CancelToken? cancelToken,
    ProgressCallback? onSendProgress,
    ProgressCallback? onReceiveProgress,
  }) async {
    return _withRetry(() => _dio.put<T>(
      path,
      data: data,
      queryParameters: queryParameters,
      options: options,
      cancelToken: cancelToken,
      onSendProgress: onSendProgress,
      onReceiveProgress: onReceiveProgress,
    ));
  }

  /// DELETE request with retry logic
  Future<Response<T>> delete<T>(
    String path, {
    dynamic data,
    Map<String, dynamic>? queryParameters,
    Options? options,
    CancelToken? cancelToken,
  }) async {
    return _withRetry(() => _dio.delete<T>(
      path,
      data: data,
      queryParameters: queryParameters,
      options: options,
      cancelToken: cancelToken,
    ));
  }

  /// Stream request (for SSE/streaming responses)
  Future<Response<ResponseBody>> getStream(
    String path, {
    Map<String, dynamic>? queryParameters,
    Options? options,
    CancelToken? cancelToken,
  }) async {
    final streamOptions = (options ?? Options()).copyWith(
      responseType: ResponseType.stream,
    );

    return _withRetry(() => _dio.get<ResponseBody>(
      path,
      queryParameters: queryParameters,
      options: streamOptions,
      cancelToken: cancelToken,
    ));
  }

  /// Execute request with retry logic
  Future<T> _withRetry<T>(Future<T> Function() operation) async {
    final retryOptions = RetryOptions(
      maxAttempts: 3,
      delayFactor: const Duration(milliseconds: 200),
      randomizationFactor: 0.1,
      maxDelay: const Duration(seconds: 5),
    );

    return retryOptions.retry(
      operation,
      retryIf: (e) => _shouldRetry(e),
      onRetry: (e, attempt) {
        _logger.w('Request failed (attempt $attempt), retrying...', error: e);
      },
    );
  }

  /// Determine if an error should trigger a retry
  bool _shouldRetry(dynamic error) {
    if (error is DioException) {
      switch (error.type) {
        case DioExceptionType.connectionTimeout:
        case DioExceptionType.sendTimeout:
        case DioExceptionType.receiveTimeout:
        case DioExceptionType.connectionError:
          return true;
        case DioExceptionType.badResponse:
          // Retry on server errors (5xx) but not client errors (4xx)
          final statusCode = error.response?.statusCode;
          return statusCode != null && statusCode >= 500;
        default:
          return false;
      }
    }
    return false;
  }
}

/// Logging interceptor for Dio
class _LoggingInterceptor extends Interceptor {
  final Logger _logger;

  _LoggingInterceptor(this._logger);

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    _logger.d('🌐 HTTP Request: ${options.method} ${options.uri}');
    if (options.data != null) {
      _logger.d('📤 Request Data: ${options.data}');
    }
    if (options.headers.isNotEmpty) {
      _logger.d('📋 Headers: ${options.headers}');
    }
    handler.next(options);
  }

  @override
  void onResponse(Response response, ResponseInterceptorHandler handler) {
    _logger.d('✅ HTTP Response: ${response.statusCode} ${response.requestOptions.uri}');
    if (response.data != null && response.data is! ResponseBody) {
      _logger.d('📥 Response Data: ${response.data}');
    }
    handler.next(response);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    _logger.e('❌ HTTP Error: ${err.type} - ${err.message}');
    if (err.response != null) {
      _logger.e('📊 Error Response: ${err.response?.statusCode} ${err.response?.data}');
    }
    handler.next(err);
  }
}

/// Retry interceptor for Dio (additional retry logic beyond the service level)
class _RetryInterceptor extends Interceptor {
  final Logger _logger;

  _RetryInterceptor(this._logger);

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    // Additional retry logic can be implemented here if needed
    // The main retry logic is handled in the service level _withRetry method
    handler.next(err);
  }
}