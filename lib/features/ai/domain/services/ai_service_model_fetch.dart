part of 'ai_service.dart';

/// Lists the models the provider offers, straight from its API.
Future<List<String>> fetchModelsImpl(AIProvider provider, String apiKey) async {
  if (apiKey.isEmpty &&
      provider != AIProvider.kobolcpp &&
      provider != AIProvider.fakeai) {
    throw Exception('API key is required for ${provider.name} provider');
  }

  final backend = AIService.backendFor(provider);
  if (backend == null) {
    return ['fakeai-fast', 'fakeai-quality', 'fakeai-creative'];
  }

  try {
    final models = await mpa.AiServiceFactory.fetchModels(
      backend: backend,
      apiKey: apiKey,
      baseUrl: AIService._baseUrlFor(provider),
    );
    return [...models]..sort();
  } on mpa.ModelFetchException catch (e) {
    final name = provider.name;
    throw Exception(switch (e.failure) {
      mpa.ModelFetchFailure.auth =>
        'Invalid API key for $name. Please check your API key in settings.',
      mpa.ModelFetchFailure.rateLimit =>
        'Rate limit exceeded for $name. Please try again later.',
      mpa.ModelFetchFailure.timeout =>
        'Connection timeout for $name. Please check your internet connection.',
      mpa.ModelFetchFailure.network =>
        'Connection error for $name. Please check your internet connection.',
      _ => 'Failed to fetch models from $name: $e',
    });
  }
}

/// A provider error that waiting can fix: the connection dropped (a phone
/// in the background often loses it for a moment), the provider was busy
/// (429, 5xx), or it did not answer in time. A batch that fails with one
/// is retried after longer waits than other errors.
class ProviderTemporaryError implements Exception {
  ProviderTemporaryError(this.message);

  final String message;

  @override
  String toString() => message;
}

/// The request was larger than the model's context window. The
/// translation session drops its oldest batches and asks again.
class ProviderContextTooLongError implements Exception {
  ProviderContextTooLongError(this.message);

  final String message;

  @override
  String toString() => message;
}

/// An error no retry can fix while the run goes on: the API key was
/// refused, or the account is out of credit. The run stops at once
/// instead of failing every remaining batch the same way.
class ProviderFatalError implements Exception {
  ProviderFatalError(this.message);

  final String message;

  @override
  String toString() => message;
}

const _busyStatuses = {500, 502, 503, 504, 520, 522, 524, 529};

final _contextTooLong = RegExp(
  r'context[ _-]?(length|window)|maximum context|prompt is too long|'
  r'too many (input )?tokens|input is too long|request too large|'
  r'exceeds? (the )?(model.?s )?(maximum|context|token)|'
  r'context_length_exceeded|reduce the length',
  caseSensitive: false,
);

final _outOfCredit = RegExp(
  r'insufficient[ _](quota|balance|credit|funds)|credit balance|'
  r'out of credits?|not enough credits?|billing|payment required|'
  r'exceeded your current quota',
  caseSensitive: false,
);

/// Whether a 400/413 error body says the prompt did not fit.
bool isContextTooLong(int? status, String? detail) =>
    (status == 400 || status == 413 || status == 422) &&
    detail != null &&
    _contextTooLong.hasMatch(detail);

/// Turns a failed model request into an error that says what happened,
/// including the provider's own explanation when it sent one. Streamed
/// requests keep their error body in a stream, which is read here.
Future<Exception> handleApiError(DioException e, AIProvider provider) async {
  final name = provider.name;
  final status = e.response?.statusCode;
  final detail = await providerErrorDetail(e.response?.data);
  String withDetail(String text) => detail == null ? text : '$text $detail';

  if (status == 401) {
    return ProviderFatalError(
      withDetail('$name refused the API key (401). Check it in Settings.'),
    );
  }
  if (status == 403) {
    return ProviderFatalError(
      withDetail('$name refused the request (403). Check the API key and model access.'),
    );
  }
  if (status == 402 || (detail != null && _outOfCredit.hasMatch(detail))) {
    return ProviderFatalError(
      withDetail('$name says the account is out of credit${status == null ? '' : ' ($status)'}.'),
    );
  }
  if (isContextTooLong(status, detail)) {
    return ProviderContextTooLongError(
      withDetail('The request was too long for the model (HTTP $status).'),
    );
  }
  if (status == 429) {
    return ProviderTemporaryError(
      withDetail('Rate limit exceeded for $name (429). Try again later.'),
    );
  }
  if (status != null && _busyStatuses.contains(status)) {
    return ProviderTemporaryError(
      withDetail('$name is busy or down for now (HTTP $status).'),
    );
  }
  if (status != null && status >= 400) {
    return Exception(withDetail('$name rejected the request (HTTP $status).'));
  }
  switch (e.type) {
    case DioExceptionType.connectionTimeout:
    case DioExceptionType.sendTimeout:
      return ProviderTemporaryError(
        'Could not reach $name in time. Check the connection.',
      );
    case DioExceptionType.receiveTimeout:
      return ProviderTemporaryError(
        '$name stopped answering (no data for '
        '${e.requestOptions.receiveTimeout?.inMinutes ?? '?'} min).',
      );
    case DioExceptionType.connectionError:
      return ProviderTemporaryError(
        'Connection to $name failed. Check the connection.',
      );
    default:
      return Exception('Request to $name failed: ${e.message ?? e.error}');
  }
}

/// The provider's own error message in [data], an error response body as
/// a map, a string or a still unread stream. Null when there is none.
Future<String?> providerErrorDetail(Object? data) async {
  Object? body = data;
  if (body is ResponseBody) {
    try {
      final bytes = <int>[];
      await for (final chunk in body.stream) {
        bytes.addAll(chunk);
        if (bytes.length > 64 * 1024) break;
      }
      body = utf8.decode(bytes, allowMalformed: true);
    } on Object {
      return null;
    }
  }
  if (body is String) {
    final text = body.trim();
    if (text.isEmpty) return null;
    try {
      body = jsonDecode(text);
    } on FormatException {
      return text.length > 500 ? '${text.substring(0, 500)}…' : text;
    }
  }
  if (body is List && body.isNotEmpty) body = body.first;
  if (body is Map) {
    final error = body['error'];
    if (error is Map && error['message'] != null) {
      return error['message'].toString();
    }
    if (error is String && error.isNotEmpty) return error;
    if (body['message'] != null) return body['message'].toString();
    if (body['detail'] != null) return body['detail'].toString();
  }
  return null;
}
