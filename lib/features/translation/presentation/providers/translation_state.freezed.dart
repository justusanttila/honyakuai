// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'translation_state.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// dart format off
T _$identity<T>(T value) => value;

/// @nodoc
mixin _$TranslationState {
  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType && other is TranslationState);
  }

  @override
  int get hashCode => runtimeType.hashCode;

  @override
  String toString() {
    return 'TranslationState()';
  }
}

/// @nodoc
class $TranslationStateCopyWith<$Res> {
  $TranslationStateCopyWith(
      TranslationState _, $Res Function(TranslationState) __);
}

/// Adds pattern-matching-related methods to [TranslationState].
extension TranslationStatePatterns on TranslationState {
  /// A variant of `map` that fallback to returning `orElse`.
  ///
  /// It is equivalent to doing:
  /// ```dart
  /// switch (sealedClass) {
  ///   case final Subclass value:
  ///     return ...;
  ///   case _:
  ///     return orElse();
  /// }
  /// ```

  @optionalTypeArgs
  TResult maybeMap<TResult extends Object?>({
    TResult Function(_Idle value)? idle,
    TResult Function(_Loading value)? loading,
    TResult Function(_Translating value)? translating,
    TResult Function(_Paused value)? paused,
    TResult Function(_Completed value)? completed,
    TResult Function(_Error value)? error,
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _Idle() when idle != null:
        return idle(_that);
      case _Loading() when loading != null:
        return loading(_that);
      case _Translating() when translating != null:
        return translating(_that);
      case _Paused() when paused != null:
        return paused(_that);
      case _Completed() when completed != null:
        return completed(_that);
      case _Error() when error != null:
        return error(_that);
      case _:
        return orElse();
    }
  }

  /// A `switch`-like method, using callbacks.
  ///
  /// Callbacks receives the raw object, upcasted.
  /// It is equivalent to doing:
  /// ```dart
  /// switch (sealedClass) {
  ///   case final Subclass value:
  ///     return ...;
  ///   case final Subclass2 value:
  ///     return ...;
  /// }
  /// ```

  @optionalTypeArgs
  TResult map<TResult extends Object?>({
    required TResult Function(_Idle value) idle,
    required TResult Function(_Loading value) loading,
    required TResult Function(_Translating value) translating,
    required TResult Function(_Paused value) paused,
    required TResult Function(_Completed value) completed,
    required TResult Function(_Error value) error,
  }) {
    final _that = this;
    switch (_that) {
      case _Idle():
        return idle(_that);
      case _Loading():
        return loading(_that);
      case _Translating():
        return translating(_that);
      case _Paused():
        return paused(_that);
      case _Completed():
        return completed(_that);
      case _Error():
        return error(_that);
      case _:
        throw StateError('Unexpected subclass');
    }
  }

  /// A variant of `map` that fallback to returning `null`.
  ///
  /// It is equivalent to doing:
  /// ```dart
  /// switch (sealedClass) {
  ///   case final Subclass value:
  ///     return ...;
  ///   case _:
  ///     return null;
  /// }
  /// ```

  @optionalTypeArgs
  TResult? mapOrNull<TResult extends Object?>({
    TResult? Function(_Idle value)? idle,
    TResult? Function(_Loading value)? loading,
    TResult? Function(_Translating value)? translating,
    TResult? Function(_Paused value)? paused,
    TResult? Function(_Completed value)? completed,
    TResult? Function(_Error value)? error,
  }) {
    final _that = this;
    switch (_that) {
      case _Idle() when idle != null:
        return idle(_that);
      case _Loading() when loading != null:
        return loading(_that);
      case _Translating() when translating != null:
        return translating(_that);
      case _Paused() when paused != null:
        return paused(_that);
      case _Completed() when completed != null:
        return completed(_that);
      case _Error() when error != null:
        return error(_that);
      case _:
        return null;
    }
  }

  /// A variant of `when` that fallback to an `orElse` callback.
  ///
  /// It is equivalent to doing:
  /// ```dart
  /// switch (sealedClass) {
  ///   case Subclass(:final field):
  ///     return ...;
  ///   case _:
  ///     return orElse();
  /// }
  /// ```

  @optionalTypeArgs
  TResult maybeWhen<TResult extends Object?>({
    TResult Function()? idle,
    TResult Function(String message)? loading,
    TResult Function(int current, int total, String currentChapter,
            double progressPercent, Duration elapsedTime)?
        translating,
    TResult Function(
            int current, int total, String lastChapter, Duration elapsedTime)?
        paused,
    TResult Function(int totalChapters, Duration totalTime, int totalTokens,
            double totalCost)?
        completed,
    TResult Function(String message, String? details)? error,
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _Idle() when idle != null:
        return idle();
      case _Loading() when loading != null:
        return loading(_that.message);
      case _Translating() when translating != null:
        return translating(_that.current, _that.total, _that.currentChapter,
            _that.progressPercent, _that.elapsedTime);
      case _Paused() when paused != null:
        return paused(
            _that.current, _that.total, _that.lastChapter, _that.elapsedTime);
      case _Completed() when completed != null:
        return completed(_that.totalChapters, _that.totalTime,
            _that.totalTokens, _that.totalCost);
      case _Error() when error != null:
        return error(_that.message, _that.details);
      case _:
        return orElse();
    }
  }

  /// A `switch`-like method, using callbacks.
  ///
  /// As opposed to `map`, this offers destructuring.
  /// It is equivalent to doing:
  /// ```dart
  /// switch (sealedClass) {
  ///   case Subclass(:final field):
  ///     return ...;
  ///   case Subclass2(:final field2):
  ///     return ...;
  /// }
  /// ```

  @optionalTypeArgs
  TResult when<TResult extends Object?>({
    required TResult Function() idle,
    required TResult Function(String message) loading,
    required TResult Function(int current, int total, String currentChapter,
            double progressPercent, Duration elapsedTime)
        translating,
    required TResult Function(
            int current, int total, String lastChapter, Duration elapsedTime)
        paused,
    required TResult Function(int totalChapters, Duration totalTime,
            int totalTokens, double totalCost)
        completed,
    required TResult Function(String message, String? details) error,
  }) {
    final _that = this;
    switch (_that) {
      case _Idle():
        return idle();
      case _Loading():
        return loading(_that.message);
      case _Translating():
        return translating(_that.current, _that.total, _that.currentChapter,
            _that.progressPercent, _that.elapsedTime);
      case _Paused():
        return paused(
            _that.current, _that.total, _that.lastChapter, _that.elapsedTime);
      case _Completed():
        return completed(_that.totalChapters, _that.totalTime,
            _that.totalTokens, _that.totalCost);
      case _Error():
        return error(_that.message, _that.details);
      case _:
        throw StateError('Unexpected subclass');
    }
  }

  /// A variant of `when` that fallback to returning `null`
  ///
  /// It is equivalent to doing:
  /// ```dart
  /// switch (sealedClass) {
  ///   case Subclass(:final field):
  ///     return ...;
  ///   case _:
  ///     return null;
  /// }
  /// ```

  @optionalTypeArgs
  TResult? whenOrNull<TResult extends Object?>({
    TResult? Function()? idle,
    TResult? Function(String message)? loading,
    TResult? Function(int current, int total, String currentChapter,
            double progressPercent, Duration elapsedTime)?
        translating,
    TResult? Function(
            int current, int total, String lastChapter, Duration elapsedTime)?
        paused,
    TResult? Function(int totalChapters, Duration totalTime, int totalTokens,
            double totalCost)?
        completed,
    TResult? Function(String message, String? details)? error,
  }) {
    final _that = this;
    switch (_that) {
      case _Idle() when idle != null:
        return idle();
      case _Loading() when loading != null:
        return loading(_that.message);
      case _Translating() when translating != null:
        return translating(_that.current, _that.total, _that.currentChapter,
            _that.progressPercent, _that.elapsedTime);
      case _Paused() when paused != null:
        return paused(
            _that.current, _that.total, _that.lastChapter, _that.elapsedTime);
      case _Completed() when completed != null:
        return completed(_that.totalChapters, _that.totalTime,
            _that.totalTokens, _that.totalCost);
      case _Error() when error != null:
        return error(_that.message, _that.details);
      case _:
        return null;
    }
  }
}

/// @nodoc

class _Idle implements TranslationState {
  const _Idle();

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType && other is _Idle);
  }

  @override
  int get hashCode => runtimeType.hashCode;

  @override
  String toString() {
    return 'TranslationState.idle()';
  }
}

/// @nodoc

class _Loading implements TranslationState {
  const _Loading({required this.message});

  final String message;

  /// Create a copy of TranslationState
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$LoadingCopyWith<_Loading> get copyWith =>
      __$LoadingCopyWithImpl<_Loading>(this, _$identity);

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _Loading &&
            (identical(other.message, message) || other.message == message));
  }

  @override
  int get hashCode => Object.hash(runtimeType, message);

  @override
  String toString() {
    return 'TranslationState.loading(message: $message)';
  }
}

/// @nodoc
abstract mixin class _$LoadingCopyWith<$Res>
    implements $TranslationStateCopyWith<$Res> {
  factory _$LoadingCopyWith(_Loading value, $Res Function(_Loading) _then) =
      __$LoadingCopyWithImpl;
  @useResult
  $Res call({String message});
}

/// @nodoc
class __$LoadingCopyWithImpl<$Res> implements _$LoadingCopyWith<$Res> {
  __$LoadingCopyWithImpl(this._self, this._then);

  final _Loading _self;
  final $Res Function(_Loading) _then;

  /// Create a copy of TranslationState
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  $Res call({
    Object? message = null,
  }) {
    return _then(_Loading(
      message: null == message
          ? _self.message
          : message // ignore: cast_nullable_to_non_nullable
              as String,
    ));
  }
}

/// @nodoc

class _Translating implements TranslationState {
  const _Translating(
      {required this.current,
      required this.total,
      required this.currentChapter,
      required this.progressPercent,
      required this.elapsedTime});

  final int current;
  final int total;
  final String currentChapter;
  final double progressPercent;
  final Duration elapsedTime;

  /// Create a copy of TranslationState
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$TranslatingCopyWith<_Translating> get copyWith =>
      __$TranslatingCopyWithImpl<_Translating>(this, _$identity);

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _Translating &&
            (identical(other.current, current) || other.current == current) &&
            (identical(other.total, total) || other.total == total) &&
            (identical(other.currentChapter, currentChapter) ||
                other.currentChapter == currentChapter) &&
            (identical(other.progressPercent, progressPercent) ||
                other.progressPercent == progressPercent) &&
            (identical(other.elapsedTime, elapsedTime) ||
                other.elapsedTime == elapsedTime));
  }

  @override
  int get hashCode => Object.hash(runtimeType, current, total, currentChapter,
      progressPercent, elapsedTime);

  @override
  String toString() {
    return 'TranslationState.translating(current: $current, total: $total, currentChapter: $currentChapter, progressPercent: $progressPercent, elapsedTime: $elapsedTime)';
  }
}

/// @nodoc
abstract mixin class _$TranslatingCopyWith<$Res>
    implements $TranslationStateCopyWith<$Res> {
  factory _$TranslatingCopyWith(
          _Translating value, $Res Function(_Translating) _then) =
      __$TranslatingCopyWithImpl;
  @useResult
  $Res call(
      {int current,
      int total,
      String currentChapter,
      double progressPercent,
      Duration elapsedTime});
}

/// @nodoc
class __$TranslatingCopyWithImpl<$Res> implements _$TranslatingCopyWith<$Res> {
  __$TranslatingCopyWithImpl(this._self, this._then);

  final _Translating _self;
  final $Res Function(_Translating) _then;

  /// Create a copy of TranslationState
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  $Res call({
    Object? current = null,
    Object? total = null,
    Object? currentChapter = null,
    Object? progressPercent = null,
    Object? elapsedTime = null,
  }) {
    return _then(_Translating(
      current: null == current
          ? _self.current
          : current // ignore: cast_nullable_to_non_nullable
              as int,
      total: null == total
          ? _self.total
          : total // ignore: cast_nullable_to_non_nullable
              as int,
      currentChapter: null == currentChapter
          ? _self.currentChapter
          : currentChapter // ignore: cast_nullable_to_non_nullable
              as String,
      progressPercent: null == progressPercent
          ? _self.progressPercent
          : progressPercent // ignore: cast_nullable_to_non_nullable
              as double,
      elapsedTime: null == elapsedTime
          ? _self.elapsedTime
          : elapsedTime // ignore: cast_nullable_to_non_nullable
              as Duration,
    ));
  }
}

/// @nodoc

class _Paused implements TranslationState {
  const _Paused(
      {required this.current,
      required this.total,
      required this.lastChapter,
      required this.elapsedTime});

  final int current;
  final int total;
  final String lastChapter;
  final Duration elapsedTime;

  /// Create a copy of TranslationState
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$PausedCopyWith<_Paused> get copyWith =>
      __$PausedCopyWithImpl<_Paused>(this, _$identity);

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _Paused &&
            (identical(other.current, current) || other.current == current) &&
            (identical(other.total, total) || other.total == total) &&
            (identical(other.lastChapter, lastChapter) ||
                other.lastChapter == lastChapter) &&
            (identical(other.elapsedTime, elapsedTime) ||
                other.elapsedTime == elapsedTime));
  }

  @override
  int get hashCode =>
      Object.hash(runtimeType, current, total, lastChapter, elapsedTime);

  @override
  String toString() {
    return 'TranslationState.paused(current: $current, total: $total, lastChapter: $lastChapter, elapsedTime: $elapsedTime)';
  }
}

/// @nodoc
abstract mixin class _$PausedCopyWith<$Res>
    implements $TranslationStateCopyWith<$Res> {
  factory _$PausedCopyWith(_Paused value, $Res Function(_Paused) _then) =
      __$PausedCopyWithImpl;
  @useResult
  $Res call({int current, int total, String lastChapter, Duration elapsedTime});
}

/// @nodoc
class __$PausedCopyWithImpl<$Res> implements _$PausedCopyWith<$Res> {
  __$PausedCopyWithImpl(this._self, this._then);

  final _Paused _self;
  final $Res Function(_Paused) _then;

  /// Create a copy of TranslationState
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  $Res call({
    Object? current = null,
    Object? total = null,
    Object? lastChapter = null,
    Object? elapsedTime = null,
  }) {
    return _then(_Paused(
      current: null == current
          ? _self.current
          : current // ignore: cast_nullable_to_non_nullable
              as int,
      total: null == total
          ? _self.total
          : total // ignore: cast_nullable_to_non_nullable
              as int,
      lastChapter: null == lastChapter
          ? _self.lastChapter
          : lastChapter // ignore: cast_nullable_to_non_nullable
              as String,
      elapsedTime: null == elapsedTime
          ? _self.elapsedTime
          : elapsedTime // ignore: cast_nullable_to_non_nullable
              as Duration,
    ));
  }
}

/// @nodoc

class _Completed implements TranslationState {
  const _Completed(
      {required this.totalChapters,
      required this.totalTime,
      required this.totalTokens,
      required this.totalCost});

  final int totalChapters;
  final Duration totalTime;
  final int totalTokens;
  final double totalCost;

  /// Create a copy of TranslationState
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$CompletedCopyWith<_Completed> get copyWith =>
      __$CompletedCopyWithImpl<_Completed>(this, _$identity);

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _Completed &&
            (identical(other.totalChapters, totalChapters) ||
                other.totalChapters == totalChapters) &&
            (identical(other.totalTime, totalTime) ||
                other.totalTime == totalTime) &&
            (identical(other.totalTokens, totalTokens) ||
                other.totalTokens == totalTokens) &&
            (identical(other.totalCost, totalCost) ||
                other.totalCost == totalCost));
  }

  @override
  int get hashCode => Object.hash(
      runtimeType, totalChapters, totalTime, totalTokens, totalCost);

  @override
  String toString() {
    return 'TranslationState.completed(totalChapters: $totalChapters, totalTime: $totalTime, totalTokens: $totalTokens, totalCost: $totalCost)';
  }
}

/// @nodoc
abstract mixin class _$CompletedCopyWith<$Res>
    implements $TranslationStateCopyWith<$Res> {
  factory _$CompletedCopyWith(
          _Completed value, $Res Function(_Completed) _then) =
      __$CompletedCopyWithImpl;
  @useResult
  $Res call(
      {int totalChapters,
      Duration totalTime,
      int totalTokens,
      double totalCost});
}

/// @nodoc
class __$CompletedCopyWithImpl<$Res> implements _$CompletedCopyWith<$Res> {
  __$CompletedCopyWithImpl(this._self, this._then);

  final _Completed _self;
  final $Res Function(_Completed) _then;

  /// Create a copy of TranslationState
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  $Res call({
    Object? totalChapters = null,
    Object? totalTime = null,
    Object? totalTokens = null,
    Object? totalCost = null,
  }) {
    return _then(_Completed(
      totalChapters: null == totalChapters
          ? _self.totalChapters
          : totalChapters // ignore: cast_nullable_to_non_nullable
              as int,
      totalTime: null == totalTime
          ? _self.totalTime
          : totalTime // ignore: cast_nullable_to_non_nullable
              as Duration,
      totalTokens: null == totalTokens
          ? _self.totalTokens
          : totalTokens // ignore: cast_nullable_to_non_nullable
              as int,
      totalCost: null == totalCost
          ? _self.totalCost
          : totalCost // ignore: cast_nullable_to_non_nullable
              as double,
    ));
  }
}

/// @nodoc

class _Error implements TranslationState {
  const _Error({required this.message, this.details});

  final String message;
  final String? details;

  /// Create a copy of TranslationState
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$ErrorCopyWith<_Error> get copyWith =>
      __$ErrorCopyWithImpl<_Error>(this, _$identity);

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _Error &&
            (identical(other.message, message) || other.message == message) &&
            (identical(other.details, details) || other.details == details));
  }

  @override
  int get hashCode => Object.hash(runtimeType, message, details);

  @override
  String toString() {
    return 'TranslationState.error(message: $message, details: $details)';
  }
}

/// @nodoc
abstract mixin class _$ErrorCopyWith<$Res>
    implements $TranslationStateCopyWith<$Res> {
  factory _$ErrorCopyWith(_Error value, $Res Function(_Error) _then) =
      __$ErrorCopyWithImpl;
  @useResult
  $Res call({String message, String? details});
}

/// @nodoc
class __$ErrorCopyWithImpl<$Res> implements _$ErrorCopyWith<$Res> {
  __$ErrorCopyWithImpl(this._self, this._then);

  final _Error _self;
  final $Res Function(_Error) _then;

  /// Create a copy of TranslationState
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  $Res call({
    Object? message = null,
    Object? details = freezed,
  }) {
    return _then(_Error(
      message: null == message
          ? _self.message
          : message // ignore: cast_nullable_to_non_nullable
              as String,
      details: freezed == details
          ? _self.details
          : details // ignore: cast_nullable_to_non_nullable
              as String?,
    ));
  }
}

/// @nodoc
mixin _$TranslationProgress {
  int get completedChapters;
  int get totalChapters;
  String? get currentChapter;
  int get totalTokensUsed;
  double get totalCostUsd;
  DateTime get startTime;
  DateTime? get pauseTime;

  /// Create a copy of TranslationProgress
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $TranslationProgressCopyWith<TranslationProgress> get copyWith =>
      _$TranslationProgressCopyWithImpl<TranslationProgress>(
          this as TranslationProgress, _$identity);

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is TranslationProgress &&
            (identical(other.completedChapters, completedChapters) ||
                other.completedChapters == completedChapters) &&
            (identical(other.totalChapters, totalChapters) ||
                other.totalChapters == totalChapters) &&
            (identical(other.currentChapter, currentChapter) ||
                other.currentChapter == currentChapter) &&
            (identical(other.totalTokensUsed, totalTokensUsed) ||
                other.totalTokensUsed == totalTokensUsed) &&
            (identical(other.totalCostUsd, totalCostUsd) ||
                other.totalCostUsd == totalCostUsd) &&
            (identical(other.startTime, startTime) ||
                other.startTime == startTime) &&
            (identical(other.pauseTime, pauseTime) ||
                other.pauseTime == pauseTime));
  }

  @override
  int get hashCode => Object.hash(runtimeType, completedChapters, totalChapters,
      currentChapter, totalTokensUsed, totalCostUsd, startTime, pauseTime);

  @override
  String toString() {
    return 'TranslationProgress(completedChapters: $completedChapters, totalChapters: $totalChapters, currentChapter: $currentChapter, totalTokensUsed: $totalTokensUsed, totalCostUsd: $totalCostUsd, startTime: $startTime, pauseTime: $pauseTime)';
  }
}

/// @nodoc
abstract mixin class $TranslationProgressCopyWith<$Res> {
  factory $TranslationProgressCopyWith(
          TranslationProgress value, $Res Function(TranslationProgress) _then) =
      _$TranslationProgressCopyWithImpl;
  @useResult
  $Res call(
      {int completedChapters,
      int totalChapters,
      String? currentChapter,
      int totalTokensUsed,
      double totalCostUsd,
      DateTime startTime,
      DateTime? pauseTime});
}

/// @nodoc
class _$TranslationProgressCopyWithImpl<$Res>
    implements $TranslationProgressCopyWith<$Res> {
  _$TranslationProgressCopyWithImpl(this._self, this._then);

  final TranslationProgress _self;
  final $Res Function(TranslationProgress) _then;

  /// Create a copy of TranslationProgress
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? completedChapters = null,
    Object? totalChapters = null,
    Object? currentChapter = freezed,
    Object? totalTokensUsed = null,
    Object? totalCostUsd = null,
    Object? startTime = null,
    Object? pauseTime = freezed,
  }) {
    return _then(_self.copyWith(
      completedChapters: null == completedChapters
          ? _self.completedChapters
          : completedChapters // ignore: cast_nullable_to_non_nullable
              as int,
      totalChapters: null == totalChapters
          ? _self.totalChapters
          : totalChapters // ignore: cast_nullable_to_non_nullable
              as int,
      currentChapter: freezed == currentChapter
          ? _self.currentChapter
          : currentChapter // ignore: cast_nullable_to_non_nullable
              as String?,
      totalTokensUsed: null == totalTokensUsed
          ? _self.totalTokensUsed
          : totalTokensUsed // ignore: cast_nullable_to_non_nullable
              as int,
      totalCostUsd: null == totalCostUsd
          ? _self.totalCostUsd
          : totalCostUsd // ignore: cast_nullable_to_non_nullable
              as double,
      startTime: null == startTime
          ? _self.startTime
          : startTime // ignore: cast_nullable_to_non_nullable
              as DateTime,
      pauseTime: freezed == pauseTime
          ? _self.pauseTime
          : pauseTime // ignore: cast_nullable_to_non_nullable
              as DateTime?,
    ));
  }
}

/// Adds pattern-matching-related methods to [TranslationProgress].
extension TranslationProgressPatterns on TranslationProgress {
  /// A variant of `map` that fallback to returning `orElse`.
  ///
  /// It is equivalent to doing:
  /// ```dart
  /// switch (sealedClass) {
  ///   case final Subclass value:
  ///     return ...;
  ///   case _:
  ///     return orElse();
  /// }
  /// ```

  @optionalTypeArgs
  TResult maybeMap<TResult extends Object?>(
    TResult Function(_TranslationProgress value)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _TranslationProgress() when $default != null:
        return $default(_that);
      case _:
        return orElse();
    }
  }

  /// A `switch`-like method, using callbacks.
  ///
  /// Callbacks receives the raw object, upcasted.
  /// It is equivalent to doing:
  /// ```dart
  /// switch (sealedClass) {
  ///   case final Subclass value:
  ///     return ...;
  ///   case final Subclass2 value:
  ///     return ...;
  /// }
  /// ```

  @optionalTypeArgs
  TResult map<TResult extends Object?>(
    TResult Function(_TranslationProgress value) $default,
  ) {
    final _that = this;
    switch (_that) {
      case _TranslationProgress():
        return $default(_that);
      case _:
        throw StateError('Unexpected subclass');
    }
  }

  /// A variant of `map` that fallback to returning `null`.
  ///
  /// It is equivalent to doing:
  /// ```dart
  /// switch (sealedClass) {
  ///   case final Subclass value:
  ///     return ...;
  ///   case _:
  ///     return null;
  /// }
  /// ```

  @optionalTypeArgs
  TResult? mapOrNull<TResult extends Object?>(
    TResult? Function(_TranslationProgress value)? $default,
  ) {
    final _that = this;
    switch (_that) {
      case _TranslationProgress() when $default != null:
        return $default(_that);
      case _:
        return null;
    }
  }

  /// A variant of `when` that fallback to an `orElse` callback.
  ///
  /// It is equivalent to doing:
  /// ```dart
  /// switch (sealedClass) {
  ///   case Subclass(:final field):
  ///     return ...;
  ///   case _:
  ///     return orElse();
  /// }
  /// ```

  @optionalTypeArgs
  TResult maybeWhen<TResult extends Object?>(
    TResult Function(
            int completedChapters,
            int totalChapters,
            String? currentChapter,
            int totalTokensUsed,
            double totalCostUsd,
            DateTime startTime,
            DateTime? pauseTime)?
        $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _TranslationProgress() when $default != null:
        return $default(
            _that.completedChapters,
            _that.totalChapters,
            _that.currentChapter,
            _that.totalTokensUsed,
            _that.totalCostUsd,
            _that.startTime,
            _that.pauseTime);
      case _:
        return orElse();
    }
  }

  /// A `switch`-like method, using callbacks.
  ///
  /// As opposed to `map`, this offers destructuring.
  /// It is equivalent to doing:
  /// ```dart
  /// switch (sealedClass) {
  ///   case Subclass(:final field):
  ///     return ...;
  ///   case Subclass2(:final field2):
  ///     return ...;
  /// }
  /// ```

  @optionalTypeArgs
  TResult when<TResult extends Object?>(
    TResult Function(
            int completedChapters,
            int totalChapters,
            String? currentChapter,
            int totalTokensUsed,
            double totalCostUsd,
            DateTime startTime,
            DateTime? pauseTime)
        $default,
  ) {
    final _that = this;
    switch (_that) {
      case _TranslationProgress():
        return $default(
            _that.completedChapters,
            _that.totalChapters,
            _that.currentChapter,
            _that.totalTokensUsed,
            _that.totalCostUsd,
            _that.startTime,
            _that.pauseTime);
      case _:
        throw StateError('Unexpected subclass');
    }
  }

  /// A variant of `when` that fallback to returning `null`
  ///
  /// It is equivalent to doing:
  /// ```dart
  /// switch (sealedClass) {
  ///   case Subclass(:final field):
  ///     return ...;
  ///   case _:
  ///     return null;
  /// }
  /// ```

  @optionalTypeArgs
  TResult? whenOrNull<TResult extends Object?>(
    TResult? Function(
            int completedChapters,
            int totalChapters,
            String? currentChapter,
            int totalTokensUsed,
            double totalCostUsd,
            DateTime startTime,
            DateTime? pauseTime)?
        $default,
  ) {
    final _that = this;
    switch (_that) {
      case _TranslationProgress() when $default != null:
        return $default(
            _that.completedChapters,
            _that.totalChapters,
            _that.currentChapter,
            _that.totalTokensUsed,
            _that.totalCostUsd,
            _that.startTime,
            _that.pauseTime);
      case _:
        return null;
    }
  }
}

/// @nodoc

class _TranslationProgress extends TranslationProgress {
  const _TranslationProgress(
      {required this.completedChapters,
      required this.totalChapters,
      required this.currentChapter,
      required this.totalTokensUsed,
      required this.totalCostUsd,
      required this.startTime,
      this.pauseTime})
      : super._();

  @override
  final int completedChapters;
  @override
  final int totalChapters;
  @override
  final String? currentChapter;
  @override
  final int totalTokensUsed;
  @override
  final double totalCostUsd;
  @override
  final DateTime startTime;
  @override
  final DateTime? pauseTime;

  /// Create a copy of TranslationProgress
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$TranslationProgressCopyWith<_TranslationProgress> get copyWith =>
      __$TranslationProgressCopyWithImpl<_TranslationProgress>(
          this, _$identity);

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _TranslationProgress &&
            (identical(other.completedChapters, completedChapters) ||
                other.completedChapters == completedChapters) &&
            (identical(other.totalChapters, totalChapters) ||
                other.totalChapters == totalChapters) &&
            (identical(other.currentChapter, currentChapter) ||
                other.currentChapter == currentChapter) &&
            (identical(other.totalTokensUsed, totalTokensUsed) ||
                other.totalTokensUsed == totalTokensUsed) &&
            (identical(other.totalCostUsd, totalCostUsd) ||
                other.totalCostUsd == totalCostUsd) &&
            (identical(other.startTime, startTime) ||
                other.startTime == startTime) &&
            (identical(other.pauseTime, pauseTime) ||
                other.pauseTime == pauseTime));
  }

  @override
  int get hashCode => Object.hash(runtimeType, completedChapters, totalChapters,
      currentChapter, totalTokensUsed, totalCostUsd, startTime, pauseTime);

  @override
  String toString() {
    return 'TranslationProgress(completedChapters: $completedChapters, totalChapters: $totalChapters, currentChapter: $currentChapter, totalTokensUsed: $totalTokensUsed, totalCostUsd: $totalCostUsd, startTime: $startTime, pauseTime: $pauseTime)';
  }
}

/// @nodoc
abstract mixin class _$TranslationProgressCopyWith<$Res>
    implements $TranslationProgressCopyWith<$Res> {
  factory _$TranslationProgressCopyWith(_TranslationProgress value,
          $Res Function(_TranslationProgress) _then) =
      __$TranslationProgressCopyWithImpl;
  @override
  @useResult
  $Res call(
      {int completedChapters,
      int totalChapters,
      String? currentChapter,
      int totalTokensUsed,
      double totalCostUsd,
      DateTime startTime,
      DateTime? pauseTime});
}

/// @nodoc
class __$TranslationProgressCopyWithImpl<$Res>
    implements _$TranslationProgressCopyWith<$Res> {
  __$TranslationProgressCopyWithImpl(this._self, this._then);

  final _TranslationProgress _self;
  final $Res Function(_TranslationProgress) _then;

  /// Create a copy of TranslationProgress
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({
    Object? completedChapters = null,
    Object? totalChapters = null,
    Object? currentChapter = freezed,
    Object? totalTokensUsed = null,
    Object? totalCostUsd = null,
    Object? startTime = null,
    Object? pauseTime = freezed,
  }) {
    return _then(_TranslationProgress(
      completedChapters: null == completedChapters
          ? _self.completedChapters
          : completedChapters // ignore: cast_nullable_to_non_nullable
              as int,
      totalChapters: null == totalChapters
          ? _self.totalChapters
          : totalChapters // ignore: cast_nullable_to_non_nullable
              as int,
      currentChapter: freezed == currentChapter
          ? _self.currentChapter
          : currentChapter // ignore: cast_nullable_to_non_nullable
              as String?,
      totalTokensUsed: null == totalTokensUsed
          ? _self.totalTokensUsed
          : totalTokensUsed // ignore: cast_nullable_to_non_nullable
              as int,
      totalCostUsd: null == totalCostUsd
          ? _self.totalCostUsd
          : totalCostUsd // ignore: cast_nullable_to_non_nullable
              as double,
      startTime: null == startTime
          ? _self.startTime
          : startTime // ignore: cast_nullable_to_non_nullable
              as DateTime,
      pauseTime: freezed == pauseTime
          ? _self.pauseTime
          : pauseTime // ignore: cast_nullable_to_non_nullable
              as DateTime?,
    ));
  }
}

// dart format on
