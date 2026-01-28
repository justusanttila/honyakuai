// coverage:ignore-file
// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'translation_state.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

T _$identity<T>(T value) => value;

final _privateConstructorUsedError = UnsupportedError(
    'It seems like you constructed your class using `MyClass._()`. This constructor is only meant to be used by freezed and you are not supposed to need it nor use it.\nPlease check the documentation here for more information: https://github.com/rrousselGit/freezed#adding-getters-and-methods-to-our-models');

/// @nodoc
mixin _$TranslationState {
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
  }) =>
      throw _privateConstructorUsedError;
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
  }) =>
      throw _privateConstructorUsedError;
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
  }) =>
      throw _privateConstructorUsedError;
  @optionalTypeArgs
  TResult map<TResult extends Object?>({
    required TResult Function(_Idle value) idle,
    required TResult Function(_Loading value) loading,
    required TResult Function(_Translating value) translating,
    required TResult Function(_Paused value) paused,
    required TResult Function(_Completed value) completed,
    required TResult Function(_Error value) error,
  }) =>
      throw _privateConstructorUsedError;
  @optionalTypeArgs
  TResult? mapOrNull<TResult extends Object?>({
    TResult? Function(_Idle value)? idle,
    TResult? Function(_Loading value)? loading,
    TResult? Function(_Translating value)? translating,
    TResult? Function(_Paused value)? paused,
    TResult? Function(_Completed value)? completed,
    TResult? Function(_Error value)? error,
  }) =>
      throw _privateConstructorUsedError;
  @optionalTypeArgs
  TResult maybeMap<TResult extends Object?>({
    TResult Function(_Idle value)? idle,
    TResult Function(_Loading value)? loading,
    TResult Function(_Translating value)? translating,
    TResult Function(_Paused value)? paused,
    TResult Function(_Completed value)? completed,
    TResult Function(_Error value)? error,
    required TResult orElse(),
  }) =>
      throw _privateConstructorUsedError;
}

/// @nodoc
abstract class $TranslationStateCopyWith<$Res> {
  factory $TranslationStateCopyWith(
          TranslationState value, $Res Function(TranslationState) then) =
      _$TranslationStateCopyWithImpl<$Res, TranslationState>;
}

/// @nodoc
class _$TranslationStateCopyWithImpl<$Res, $Val extends TranslationState>
    implements $TranslationStateCopyWith<$Res> {
  _$TranslationStateCopyWithImpl(this._value, this._then);

  // ignore: unused_field
  final $Val _value;
  // ignore: unused_field
  final $Res Function($Val) _then;
}

/// @nodoc
abstract class _$$IdleImplCopyWith<$Res> {
  factory _$$IdleImplCopyWith(
          _$IdleImpl value, $Res Function(_$IdleImpl) then) =
      __$$IdleImplCopyWithImpl<$Res>;
}

/// @nodoc
class __$$IdleImplCopyWithImpl<$Res>
    extends _$TranslationStateCopyWithImpl<$Res, _$IdleImpl>
    implements _$$IdleImplCopyWith<$Res> {
  __$$IdleImplCopyWithImpl(_$IdleImpl _value, $Res Function(_$IdleImpl) _then)
      : super(_value, _then);
}

/// @nodoc

class _$IdleImpl implements _Idle {
  const _$IdleImpl();

  @override
  String toString() {
    return 'TranslationState.idle()';
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType && other is _$IdleImpl);
  }

  @override
  int get hashCode => runtimeType.hashCode;

  @override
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
    return idle();
  }

  @override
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
    return idle?.call();
  }

  @override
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
    if (idle != null) {
      return idle();
    }
    return orElse();
  }

  @override
  @optionalTypeArgs
  TResult map<TResult extends Object?>({
    required TResult Function(_Idle value) idle,
    required TResult Function(_Loading value) loading,
    required TResult Function(_Translating value) translating,
    required TResult Function(_Paused value) paused,
    required TResult Function(_Completed value) completed,
    required TResult Function(_Error value) error,
  }) {
    return idle(this);
  }

  @override
  @optionalTypeArgs
  TResult? mapOrNull<TResult extends Object?>({
    TResult? Function(_Idle value)? idle,
    TResult? Function(_Loading value)? loading,
    TResult? Function(_Translating value)? translating,
    TResult? Function(_Paused value)? paused,
    TResult? Function(_Completed value)? completed,
    TResult? Function(_Error value)? error,
  }) {
    return idle?.call(this);
  }

  @override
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
    if (idle != null) {
      return idle(this);
    }
    return orElse();
  }
}

abstract class _Idle implements TranslationState {
  const factory _Idle() = _$IdleImpl;
}

/// @nodoc
abstract class _$$LoadingImplCopyWith<$Res> {
  factory _$$LoadingImplCopyWith(
          _$LoadingImpl value, $Res Function(_$LoadingImpl) then) =
      __$$LoadingImplCopyWithImpl<$Res>;
  @useResult
  $Res call({String message});
}

/// @nodoc
class __$$LoadingImplCopyWithImpl<$Res>
    extends _$TranslationStateCopyWithImpl<$Res, _$LoadingImpl>
    implements _$$LoadingImplCopyWith<$Res> {
  __$$LoadingImplCopyWithImpl(
      _$LoadingImpl _value, $Res Function(_$LoadingImpl) _then)
      : super(_value, _then);

  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? message = null,
  }) {
    return _then(_$LoadingImpl(
      message: null == message
          ? _value.message
          : message // ignore: cast_nullable_to_non_nullable
              as String,
    ));
  }
}

/// @nodoc

class _$LoadingImpl implements _Loading {
  const _$LoadingImpl({required this.message});

  @override
  final String message;

  @override
  String toString() {
    return 'TranslationState.loading(message: $message)';
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _$LoadingImpl &&
            (identical(other.message, message) || other.message == message));
  }

  @override
  int get hashCode => Object.hash(runtimeType, message);

  @JsonKey(ignore: true)
  @override
  @pragma('vm:prefer-inline')
  _$$LoadingImplCopyWith<_$LoadingImpl> get copyWith =>
      __$$LoadingImplCopyWithImpl<_$LoadingImpl>(this, _$identity);

  @override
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
    return loading(message);
  }

  @override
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
    return loading?.call(message);
  }

  @override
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
    if (loading != null) {
      return loading(message);
    }
    return orElse();
  }

  @override
  @optionalTypeArgs
  TResult map<TResult extends Object?>({
    required TResult Function(_Idle value) idle,
    required TResult Function(_Loading value) loading,
    required TResult Function(_Translating value) translating,
    required TResult Function(_Paused value) paused,
    required TResult Function(_Completed value) completed,
    required TResult Function(_Error value) error,
  }) {
    return loading(this);
  }

  @override
  @optionalTypeArgs
  TResult? mapOrNull<TResult extends Object?>({
    TResult? Function(_Idle value)? idle,
    TResult? Function(_Loading value)? loading,
    TResult? Function(_Translating value)? translating,
    TResult? Function(_Paused value)? paused,
    TResult? Function(_Completed value)? completed,
    TResult? Function(_Error value)? error,
  }) {
    return loading?.call(this);
  }

  @override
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
    if (loading != null) {
      return loading(this);
    }
    return orElse();
  }
}

abstract class _Loading implements TranslationState {
  const factory _Loading({required final String message}) = _$LoadingImpl;

  String get message;
  @JsonKey(ignore: true)
  _$$LoadingImplCopyWith<_$LoadingImpl> get copyWith =>
      throw _privateConstructorUsedError;
}

/// @nodoc
abstract class _$$TranslatingImplCopyWith<$Res> {
  factory _$$TranslatingImplCopyWith(
          _$TranslatingImpl value, $Res Function(_$TranslatingImpl) then) =
      __$$TranslatingImplCopyWithImpl<$Res>;
  @useResult
  $Res call(
      {int current,
      int total,
      String currentChapter,
      double progressPercent,
      Duration elapsedTime});
}

/// @nodoc
class __$$TranslatingImplCopyWithImpl<$Res>
    extends _$TranslationStateCopyWithImpl<$Res, _$TranslatingImpl>
    implements _$$TranslatingImplCopyWith<$Res> {
  __$$TranslatingImplCopyWithImpl(
      _$TranslatingImpl _value, $Res Function(_$TranslatingImpl) _then)
      : super(_value, _then);

  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? current = null,
    Object? total = null,
    Object? currentChapter = null,
    Object? progressPercent = null,
    Object? elapsedTime = null,
  }) {
    return _then(_$TranslatingImpl(
      current: null == current
          ? _value.current
          : current // ignore: cast_nullable_to_non_nullable
              as int,
      total: null == total
          ? _value.total
          : total // ignore: cast_nullable_to_non_nullable
              as int,
      currentChapter: null == currentChapter
          ? _value.currentChapter
          : currentChapter // ignore: cast_nullable_to_non_nullable
              as String,
      progressPercent: null == progressPercent
          ? _value.progressPercent
          : progressPercent // ignore: cast_nullable_to_non_nullable
              as double,
      elapsedTime: null == elapsedTime
          ? _value.elapsedTime
          : elapsedTime // ignore: cast_nullable_to_non_nullable
              as Duration,
    ));
  }
}

/// @nodoc

class _$TranslatingImpl implements _Translating {
  const _$TranslatingImpl(
      {required this.current,
      required this.total,
      required this.currentChapter,
      required this.progressPercent,
      required this.elapsedTime});

  @override
  final int current;
  @override
  final int total;
  @override
  final String currentChapter;
  @override
  final double progressPercent;
  @override
  final Duration elapsedTime;

  @override
  String toString() {
    return 'TranslationState.translating(current: $current, total: $total, currentChapter: $currentChapter, progressPercent: $progressPercent, elapsedTime: $elapsedTime)';
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _$TranslatingImpl &&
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

  @JsonKey(ignore: true)
  @override
  @pragma('vm:prefer-inline')
  _$$TranslatingImplCopyWith<_$TranslatingImpl> get copyWith =>
      __$$TranslatingImplCopyWithImpl<_$TranslatingImpl>(this, _$identity);

  @override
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
    return translating(
        current, total, currentChapter, progressPercent, elapsedTime);
  }

  @override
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
    return translating?.call(
        current, total, currentChapter, progressPercent, elapsedTime);
  }

  @override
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
    if (translating != null) {
      return translating(
          current, total, currentChapter, progressPercent, elapsedTime);
    }
    return orElse();
  }

  @override
  @optionalTypeArgs
  TResult map<TResult extends Object?>({
    required TResult Function(_Idle value) idle,
    required TResult Function(_Loading value) loading,
    required TResult Function(_Translating value) translating,
    required TResult Function(_Paused value) paused,
    required TResult Function(_Completed value) completed,
    required TResult Function(_Error value) error,
  }) {
    return translating(this);
  }

  @override
  @optionalTypeArgs
  TResult? mapOrNull<TResult extends Object?>({
    TResult? Function(_Idle value)? idle,
    TResult? Function(_Loading value)? loading,
    TResult? Function(_Translating value)? translating,
    TResult? Function(_Paused value)? paused,
    TResult? Function(_Completed value)? completed,
    TResult? Function(_Error value)? error,
  }) {
    return translating?.call(this);
  }

  @override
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
    if (translating != null) {
      return translating(this);
    }
    return orElse();
  }
}

abstract class _Translating implements TranslationState {
  const factory _Translating(
      {required final int current,
      required final int total,
      required final String currentChapter,
      required final double progressPercent,
      required final Duration elapsedTime}) = _$TranslatingImpl;

  int get current;
  int get total;
  String get currentChapter;
  double get progressPercent;
  Duration get elapsedTime;
  @JsonKey(ignore: true)
  _$$TranslatingImplCopyWith<_$TranslatingImpl> get copyWith =>
      throw _privateConstructorUsedError;
}

/// @nodoc
abstract class _$$PausedImplCopyWith<$Res> {
  factory _$$PausedImplCopyWith(
          _$PausedImpl value, $Res Function(_$PausedImpl) then) =
      __$$PausedImplCopyWithImpl<$Res>;
  @useResult
  $Res call({int current, int total, String lastChapter, Duration elapsedTime});
}

/// @nodoc
class __$$PausedImplCopyWithImpl<$Res>
    extends _$TranslationStateCopyWithImpl<$Res, _$PausedImpl>
    implements _$$PausedImplCopyWith<$Res> {
  __$$PausedImplCopyWithImpl(
      _$PausedImpl _value, $Res Function(_$PausedImpl) _then)
      : super(_value, _then);

  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? current = null,
    Object? total = null,
    Object? lastChapter = null,
    Object? elapsedTime = null,
  }) {
    return _then(_$PausedImpl(
      current: null == current
          ? _value.current
          : current // ignore: cast_nullable_to_non_nullable
              as int,
      total: null == total
          ? _value.total
          : total // ignore: cast_nullable_to_non_nullable
              as int,
      lastChapter: null == lastChapter
          ? _value.lastChapter
          : lastChapter // ignore: cast_nullable_to_non_nullable
              as String,
      elapsedTime: null == elapsedTime
          ? _value.elapsedTime
          : elapsedTime // ignore: cast_nullable_to_non_nullable
              as Duration,
    ));
  }
}

/// @nodoc

class _$PausedImpl implements _Paused {
  const _$PausedImpl(
      {required this.current,
      required this.total,
      required this.lastChapter,
      required this.elapsedTime});

  @override
  final int current;
  @override
  final int total;
  @override
  final String lastChapter;
  @override
  final Duration elapsedTime;

  @override
  String toString() {
    return 'TranslationState.paused(current: $current, total: $total, lastChapter: $lastChapter, elapsedTime: $elapsedTime)';
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _$PausedImpl &&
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

  @JsonKey(ignore: true)
  @override
  @pragma('vm:prefer-inline')
  _$$PausedImplCopyWith<_$PausedImpl> get copyWith =>
      __$$PausedImplCopyWithImpl<_$PausedImpl>(this, _$identity);

  @override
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
    return paused(current, total, lastChapter, elapsedTime);
  }

  @override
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
    return paused?.call(current, total, lastChapter, elapsedTime);
  }

  @override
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
    if (paused != null) {
      return paused(current, total, lastChapter, elapsedTime);
    }
    return orElse();
  }

  @override
  @optionalTypeArgs
  TResult map<TResult extends Object?>({
    required TResult Function(_Idle value) idle,
    required TResult Function(_Loading value) loading,
    required TResult Function(_Translating value) translating,
    required TResult Function(_Paused value) paused,
    required TResult Function(_Completed value) completed,
    required TResult Function(_Error value) error,
  }) {
    return paused(this);
  }

  @override
  @optionalTypeArgs
  TResult? mapOrNull<TResult extends Object?>({
    TResult? Function(_Idle value)? idle,
    TResult? Function(_Loading value)? loading,
    TResult? Function(_Translating value)? translating,
    TResult? Function(_Paused value)? paused,
    TResult? Function(_Completed value)? completed,
    TResult? Function(_Error value)? error,
  }) {
    return paused?.call(this);
  }

  @override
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
    if (paused != null) {
      return paused(this);
    }
    return orElse();
  }
}

abstract class _Paused implements TranslationState {
  const factory _Paused(
      {required final int current,
      required final int total,
      required final String lastChapter,
      required final Duration elapsedTime}) = _$PausedImpl;

  int get current;
  int get total;
  String get lastChapter;
  Duration get elapsedTime;
  @JsonKey(ignore: true)
  _$$PausedImplCopyWith<_$PausedImpl> get copyWith =>
      throw _privateConstructorUsedError;
}

/// @nodoc
abstract class _$$CompletedImplCopyWith<$Res> {
  factory _$$CompletedImplCopyWith(
          _$CompletedImpl value, $Res Function(_$CompletedImpl) then) =
      __$$CompletedImplCopyWithImpl<$Res>;
  @useResult
  $Res call(
      {int totalChapters,
      Duration totalTime,
      int totalTokens,
      double totalCost});
}

/// @nodoc
class __$$CompletedImplCopyWithImpl<$Res>
    extends _$TranslationStateCopyWithImpl<$Res, _$CompletedImpl>
    implements _$$CompletedImplCopyWith<$Res> {
  __$$CompletedImplCopyWithImpl(
      _$CompletedImpl _value, $Res Function(_$CompletedImpl) _then)
      : super(_value, _then);

  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? totalChapters = null,
    Object? totalTime = null,
    Object? totalTokens = null,
    Object? totalCost = null,
  }) {
    return _then(_$CompletedImpl(
      totalChapters: null == totalChapters
          ? _value.totalChapters
          : totalChapters // ignore: cast_nullable_to_non_nullable
              as int,
      totalTime: null == totalTime
          ? _value.totalTime
          : totalTime // ignore: cast_nullable_to_non_nullable
              as Duration,
      totalTokens: null == totalTokens
          ? _value.totalTokens
          : totalTokens // ignore: cast_nullable_to_non_nullable
              as int,
      totalCost: null == totalCost
          ? _value.totalCost
          : totalCost // ignore: cast_nullable_to_non_nullable
              as double,
    ));
  }
}

/// @nodoc

class _$CompletedImpl implements _Completed {
  const _$CompletedImpl(
      {required this.totalChapters,
      required this.totalTime,
      required this.totalTokens,
      required this.totalCost});

  @override
  final int totalChapters;
  @override
  final Duration totalTime;
  @override
  final int totalTokens;
  @override
  final double totalCost;

  @override
  String toString() {
    return 'TranslationState.completed(totalChapters: $totalChapters, totalTime: $totalTime, totalTokens: $totalTokens, totalCost: $totalCost)';
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _$CompletedImpl &&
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

  @JsonKey(ignore: true)
  @override
  @pragma('vm:prefer-inline')
  _$$CompletedImplCopyWith<_$CompletedImpl> get copyWith =>
      __$$CompletedImplCopyWithImpl<_$CompletedImpl>(this, _$identity);

  @override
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
    return completed(totalChapters, totalTime, totalTokens, totalCost);
  }

  @override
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
    return completed?.call(totalChapters, totalTime, totalTokens, totalCost);
  }

  @override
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
    if (completed != null) {
      return completed(totalChapters, totalTime, totalTokens, totalCost);
    }
    return orElse();
  }

  @override
  @optionalTypeArgs
  TResult map<TResult extends Object?>({
    required TResult Function(_Idle value) idle,
    required TResult Function(_Loading value) loading,
    required TResult Function(_Translating value) translating,
    required TResult Function(_Paused value) paused,
    required TResult Function(_Completed value) completed,
    required TResult Function(_Error value) error,
  }) {
    return completed(this);
  }

  @override
  @optionalTypeArgs
  TResult? mapOrNull<TResult extends Object?>({
    TResult? Function(_Idle value)? idle,
    TResult? Function(_Loading value)? loading,
    TResult? Function(_Translating value)? translating,
    TResult? Function(_Paused value)? paused,
    TResult? Function(_Completed value)? completed,
    TResult? Function(_Error value)? error,
  }) {
    return completed?.call(this);
  }

  @override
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
    if (completed != null) {
      return completed(this);
    }
    return orElse();
  }
}

abstract class _Completed implements TranslationState {
  const factory _Completed(
      {required final int totalChapters,
      required final Duration totalTime,
      required final int totalTokens,
      required final double totalCost}) = _$CompletedImpl;

  int get totalChapters;
  Duration get totalTime;
  int get totalTokens;
  double get totalCost;
  @JsonKey(ignore: true)
  _$$CompletedImplCopyWith<_$CompletedImpl> get copyWith =>
      throw _privateConstructorUsedError;
}

/// @nodoc
abstract class _$$ErrorImplCopyWith<$Res> {
  factory _$$ErrorImplCopyWith(
          _$ErrorImpl value, $Res Function(_$ErrorImpl) then) =
      __$$ErrorImplCopyWithImpl<$Res>;
  @useResult
  $Res call({String message, String? details});
}

/// @nodoc
class __$$ErrorImplCopyWithImpl<$Res>
    extends _$TranslationStateCopyWithImpl<$Res, _$ErrorImpl>
    implements _$$ErrorImplCopyWith<$Res> {
  __$$ErrorImplCopyWithImpl(
      _$ErrorImpl _value, $Res Function(_$ErrorImpl) _then)
      : super(_value, _then);

  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? message = null,
    Object? details = freezed,
  }) {
    return _then(_$ErrorImpl(
      message: null == message
          ? _value.message
          : message // ignore: cast_nullable_to_non_nullable
              as String,
      details: freezed == details
          ? _value.details
          : details // ignore: cast_nullable_to_non_nullable
              as String?,
    ));
  }
}

/// @nodoc

class _$ErrorImpl implements _Error {
  const _$ErrorImpl({required this.message, this.details});

  @override
  final String message;
  @override
  final String? details;

  @override
  String toString() {
    return 'TranslationState.error(message: $message, details: $details)';
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _$ErrorImpl &&
            (identical(other.message, message) || other.message == message) &&
            (identical(other.details, details) || other.details == details));
  }

  @override
  int get hashCode => Object.hash(runtimeType, message, details);

  @JsonKey(ignore: true)
  @override
  @pragma('vm:prefer-inline')
  _$$ErrorImplCopyWith<_$ErrorImpl> get copyWith =>
      __$$ErrorImplCopyWithImpl<_$ErrorImpl>(this, _$identity);

  @override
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
    return error(message, details);
  }

  @override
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
    return error?.call(message, details);
  }

  @override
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
    if (error != null) {
      return error(message, details);
    }
    return orElse();
  }

  @override
  @optionalTypeArgs
  TResult map<TResult extends Object?>({
    required TResult Function(_Idle value) idle,
    required TResult Function(_Loading value) loading,
    required TResult Function(_Translating value) translating,
    required TResult Function(_Paused value) paused,
    required TResult Function(_Completed value) completed,
    required TResult Function(_Error value) error,
  }) {
    return error(this);
  }

  @override
  @optionalTypeArgs
  TResult? mapOrNull<TResult extends Object?>({
    TResult? Function(_Idle value)? idle,
    TResult? Function(_Loading value)? loading,
    TResult? Function(_Translating value)? translating,
    TResult? Function(_Paused value)? paused,
    TResult? Function(_Completed value)? completed,
    TResult? Function(_Error value)? error,
  }) {
    return error?.call(this);
  }

  @override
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
    if (error != null) {
      return error(this);
    }
    return orElse();
  }
}

abstract class _Error implements TranslationState {
  const factory _Error({required final String message, final String? details}) =
      _$ErrorImpl;

  String get message;
  String? get details;
  @JsonKey(ignore: true)
  _$$ErrorImplCopyWith<_$ErrorImpl> get copyWith =>
      throw _privateConstructorUsedError;
}

/// @nodoc
mixin _$TranslationProgress {
  int get completedChapters => throw _privateConstructorUsedError;
  int get totalChapters => throw _privateConstructorUsedError;
  String? get currentChapter => throw _privateConstructorUsedError;
  int get totalTokensUsed => throw _privateConstructorUsedError;
  double get totalCostUsd => throw _privateConstructorUsedError;
  DateTime get startTime => throw _privateConstructorUsedError;
  DateTime? get pauseTime => throw _privateConstructorUsedError;

  @JsonKey(ignore: true)
  $TranslationProgressCopyWith<TranslationProgress> get copyWith =>
      throw _privateConstructorUsedError;
}

/// @nodoc
abstract class $TranslationProgressCopyWith<$Res> {
  factory $TranslationProgressCopyWith(
          TranslationProgress value, $Res Function(TranslationProgress) then) =
      _$TranslationProgressCopyWithImpl<$Res, TranslationProgress>;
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
class _$TranslationProgressCopyWithImpl<$Res, $Val extends TranslationProgress>
    implements $TranslationProgressCopyWith<$Res> {
  _$TranslationProgressCopyWithImpl(this._value, this._then);

  // ignore: unused_field
  final $Val _value;
  // ignore: unused_field
  final $Res Function($Val) _then;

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
    return _then(_value.copyWith(
      completedChapters: null == completedChapters
          ? _value.completedChapters
          : completedChapters // ignore: cast_nullable_to_non_nullable
              as int,
      totalChapters: null == totalChapters
          ? _value.totalChapters
          : totalChapters // ignore: cast_nullable_to_non_nullable
              as int,
      currentChapter: freezed == currentChapter
          ? _value.currentChapter
          : currentChapter // ignore: cast_nullable_to_non_nullable
              as String?,
      totalTokensUsed: null == totalTokensUsed
          ? _value.totalTokensUsed
          : totalTokensUsed // ignore: cast_nullable_to_non_nullable
              as int,
      totalCostUsd: null == totalCostUsd
          ? _value.totalCostUsd
          : totalCostUsd // ignore: cast_nullable_to_non_nullable
              as double,
      startTime: null == startTime
          ? _value.startTime
          : startTime // ignore: cast_nullable_to_non_nullable
              as DateTime,
      pauseTime: freezed == pauseTime
          ? _value.pauseTime
          : pauseTime // ignore: cast_nullable_to_non_nullable
              as DateTime?,
    ) as $Val);
  }
}

/// @nodoc
abstract class _$$TranslationProgressImplCopyWith<$Res>
    implements $TranslationProgressCopyWith<$Res> {
  factory _$$TranslationProgressImplCopyWith(_$TranslationProgressImpl value,
          $Res Function(_$TranslationProgressImpl) then) =
      __$$TranslationProgressImplCopyWithImpl<$Res>;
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
class __$$TranslationProgressImplCopyWithImpl<$Res>
    extends _$TranslationProgressCopyWithImpl<$Res, _$TranslationProgressImpl>
    implements _$$TranslationProgressImplCopyWith<$Res> {
  __$$TranslationProgressImplCopyWithImpl(_$TranslationProgressImpl _value,
      $Res Function(_$TranslationProgressImpl) _then)
      : super(_value, _then);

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
    return _then(_$TranslationProgressImpl(
      completedChapters: null == completedChapters
          ? _value.completedChapters
          : completedChapters // ignore: cast_nullable_to_non_nullable
              as int,
      totalChapters: null == totalChapters
          ? _value.totalChapters
          : totalChapters // ignore: cast_nullable_to_non_nullable
              as int,
      currentChapter: freezed == currentChapter
          ? _value.currentChapter
          : currentChapter // ignore: cast_nullable_to_non_nullable
              as String?,
      totalTokensUsed: null == totalTokensUsed
          ? _value.totalTokensUsed
          : totalTokensUsed // ignore: cast_nullable_to_non_nullable
              as int,
      totalCostUsd: null == totalCostUsd
          ? _value.totalCostUsd
          : totalCostUsd // ignore: cast_nullable_to_non_nullable
              as double,
      startTime: null == startTime
          ? _value.startTime
          : startTime // ignore: cast_nullable_to_non_nullable
              as DateTime,
      pauseTime: freezed == pauseTime
          ? _value.pauseTime
          : pauseTime // ignore: cast_nullable_to_non_nullable
              as DateTime?,
    ));
  }
}

/// @nodoc

class _$TranslationProgressImpl extends _TranslationProgress {
  const _$TranslationProgressImpl(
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

  @override
  String toString() {
    return 'TranslationProgress(completedChapters: $completedChapters, totalChapters: $totalChapters, currentChapter: $currentChapter, totalTokensUsed: $totalTokensUsed, totalCostUsd: $totalCostUsd, startTime: $startTime, pauseTime: $pauseTime)';
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _$TranslationProgressImpl &&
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

  @JsonKey(ignore: true)
  @override
  @pragma('vm:prefer-inline')
  _$$TranslationProgressImplCopyWith<_$TranslationProgressImpl> get copyWith =>
      __$$TranslationProgressImplCopyWithImpl<_$TranslationProgressImpl>(
          this, _$identity);
}

abstract class _TranslationProgress extends TranslationProgress {
  const factory _TranslationProgress(
      {required final int completedChapters,
      required final int totalChapters,
      required final String? currentChapter,
      required final int totalTokensUsed,
      required final double totalCostUsd,
      required final DateTime startTime,
      final DateTime? pauseTime}) = _$TranslationProgressImpl;
  const _TranslationProgress._() : super._();

  @override
  int get completedChapters;
  @override
  int get totalChapters;
  @override
  String? get currentChapter;
  @override
  int get totalTokensUsed;
  @override
  double get totalCostUsd;
  @override
  DateTime get startTime;
  @override
  DateTime? get pauseTime;
  @override
  @JsonKey(ignore: true)
  _$$TranslationProgressImplCopyWith<_$TranslationProgressImpl> get copyWith =>
      throw _privateConstructorUsedError;
}
