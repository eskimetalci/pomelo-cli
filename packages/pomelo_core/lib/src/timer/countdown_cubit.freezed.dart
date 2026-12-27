// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'countdown_cubit.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// dart format off
T _$identity<T>(T value) => value;
/// @nodoc
mixin _$CountdownState {

 CountdownConfig get config;
/// Create a copy of CountdownState
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$CountdownStateCopyWith<CountdownState> get copyWith => _$CountdownStateCopyWithImpl<CountdownState>(this as CountdownState, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is CountdownState&&(identical(other.config, config) || other.config == config));
}


@override
int get hashCode => Object.hash(runtimeType,config);

@override
String toString() {
  return 'CountdownState(config: $config)';
}


}

/// @nodoc
abstract mixin class $CountdownStateCopyWith<$Res>  {
  factory $CountdownStateCopyWith(CountdownState value, $Res Function(CountdownState) _then) = _$CountdownStateCopyWithImpl;
@useResult
$Res call({
 CountdownConfig config
});




}
/// @nodoc
class _$CountdownStateCopyWithImpl<$Res>
    implements $CountdownStateCopyWith<$Res> {
  _$CountdownStateCopyWithImpl(this._self, this._then);

  final CountdownState _self;
  final $Res Function(CountdownState) _then;

/// Create a copy of CountdownState
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? config = null,}) {
  return _then(_self.copyWith(
config: null == config ? _self.config : config // ignore: cast_nullable_to_non_nullable
as CountdownConfig,
  ));
}

}


/// Adds pattern-matching-related methods to [CountdownState].
extension CountdownStatePatterns on CountdownState {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>({TResult Function( _Idle value)?  idle,TResult Function( _Completed value)?  completed,TResult Function( _Running value)?  running,TResult Function( _Paused value)?  paused,required TResult orElse(),}){
final _that = this;
switch (_that) {
case _Idle() when idle != null:
return idle(_that);case _Completed() when completed != null:
return completed(_that);case _Running() when running != null:
return running(_that);case _Paused() when paused != null:
return paused(_that);case _:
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

@optionalTypeArgs TResult map<TResult extends Object?>({required TResult Function( _Idle value)  idle,required TResult Function( _Completed value)  completed,required TResult Function( _Running value)  running,required TResult Function( _Paused value)  paused,}){
final _that = this;
switch (_that) {
case _Idle():
return idle(_that);case _Completed():
return completed(_that);case _Running():
return running(_that);case _Paused():
return paused(_that);case _:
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>({TResult? Function( _Idle value)?  idle,TResult? Function( _Completed value)?  completed,TResult? Function( _Running value)?  running,TResult? Function( _Paused value)?  paused,}){
final _that = this;
switch (_that) {
case _Idle() when idle != null:
return idle(_that);case _Completed() when completed != null:
return completed(_that);case _Running() when running != null:
return running(_that);case _Paused() when paused != null:
return paused(_that);case _:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>({TResult Function( CountdownConfig config)?  idle,TResult Function( CountdownConfig config,  TimerPhase completedPhase,  int completedInCycle,  bool isCycleComplete)?  completed,TResult Function( CountdownConfig config,  TimerPhase phase,  DateTime endTime,  int remainingFocusCycles,  int? totalSeconds)?  running,TResult Function( CountdownConfig config,  TimerPhase phase,  int remainingSeconds,  int remainingFocusCycles,  int? totalSeconds)?  paused,required TResult orElse(),}) {final _that = this;
switch (_that) {
case _Idle() when idle != null:
return idle(_that.config);case _Completed() when completed != null:
return completed(_that.config,_that.completedPhase,_that.completedInCycle,_that.isCycleComplete);case _Running() when running != null:
return running(_that.config,_that.phase,_that.endTime,_that.remainingFocusCycles,_that.totalSeconds);case _Paused() when paused != null:
return paused(_that.config,_that.phase,_that.remainingSeconds,_that.remainingFocusCycles,_that.totalSeconds);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>({required TResult Function( CountdownConfig config)  idle,required TResult Function( CountdownConfig config,  TimerPhase completedPhase,  int completedInCycle,  bool isCycleComplete)  completed,required TResult Function( CountdownConfig config,  TimerPhase phase,  DateTime endTime,  int remainingFocusCycles,  int? totalSeconds)  running,required TResult Function( CountdownConfig config,  TimerPhase phase,  int remainingSeconds,  int remainingFocusCycles,  int? totalSeconds)  paused,}) {final _that = this;
switch (_that) {
case _Idle():
return idle(_that.config);case _Completed():
return completed(_that.config,_that.completedPhase,_that.completedInCycle,_that.isCycleComplete);case _Running():
return running(_that.config,_that.phase,_that.endTime,_that.remainingFocusCycles,_that.totalSeconds);case _Paused():
return paused(_that.config,_that.phase,_that.remainingSeconds,_that.remainingFocusCycles,_that.totalSeconds);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>({TResult? Function( CountdownConfig config)?  idle,TResult? Function( CountdownConfig config,  TimerPhase completedPhase,  int completedInCycle,  bool isCycleComplete)?  completed,TResult? Function( CountdownConfig config,  TimerPhase phase,  DateTime endTime,  int remainingFocusCycles,  int? totalSeconds)?  running,TResult? Function( CountdownConfig config,  TimerPhase phase,  int remainingSeconds,  int remainingFocusCycles,  int? totalSeconds)?  paused,}) {final _that = this;
switch (_that) {
case _Idle() when idle != null:
return idle(_that.config);case _Completed() when completed != null:
return completed(_that.config,_that.completedPhase,_that.completedInCycle,_that.isCycleComplete);case _Running() when running != null:
return running(_that.config,_that.phase,_that.endTime,_that.remainingFocusCycles,_that.totalSeconds);case _Paused() when paused != null:
return paused(_that.config,_that.phase,_that.remainingSeconds,_that.remainingFocusCycles,_that.totalSeconds);case _:
  return null;

}
}

}

/// @nodoc


class _Idle extends CountdownState {
  const _Idle({required this.config}): super._();
  

@override final  CountdownConfig config;

/// Create a copy of CountdownState
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$IdleCopyWith<_Idle> get copyWith => __$IdleCopyWithImpl<_Idle>(this, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is _Idle&&(identical(other.config, config) || other.config == config));
}


@override
int get hashCode => Object.hash(runtimeType,config);

@override
String toString() {
  return 'CountdownState.idle(config: $config)';
}


}

/// @nodoc
abstract mixin class _$IdleCopyWith<$Res> implements $CountdownStateCopyWith<$Res> {
  factory _$IdleCopyWith(_Idle value, $Res Function(_Idle) _then) = __$IdleCopyWithImpl;
@override @useResult
$Res call({
 CountdownConfig config
});




}
/// @nodoc
class __$IdleCopyWithImpl<$Res>
    implements _$IdleCopyWith<$Res> {
  __$IdleCopyWithImpl(this._self, this._then);

  final _Idle _self;
  final $Res Function(_Idle) _then;

/// Create a copy of CountdownState
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? config = null,}) {
  return _then(_Idle(
config: null == config ? _self.config : config // ignore: cast_nullable_to_non_nullable
as CountdownConfig,
  ));
}


}

/// @nodoc


class _Completed extends CountdownState {
  const _Completed({required this.config, required this.completedPhase, required this.completedInCycle, this.isCycleComplete = false}): super._();
  

@override final  CountdownConfig config;
 final  TimerPhase completedPhase;
/// How many focus sessions are done in the current cycle.
 final  int completedInCycle;
/// True when the last focus session of a cycle just finished.
@JsonKey() final  bool isCycleComplete;

/// Create a copy of CountdownState
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$CompletedCopyWith<_Completed> get copyWith => __$CompletedCopyWithImpl<_Completed>(this, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is _Completed&&(identical(other.config, config) || other.config == config)&&(identical(other.completedPhase, completedPhase) || other.completedPhase == completedPhase)&&(identical(other.completedInCycle, completedInCycle) || other.completedInCycle == completedInCycle)&&(identical(other.isCycleComplete, isCycleComplete) || other.isCycleComplete == isCycleComplete));
}


@override
int get hashCode => Object.hash(runtimeType,config,completedPhase,completedInCycle,isCycleComplete);

@override
String toString() {
  return 'CountdownState.completed(config: $config, completedPhase: $completedPhase, completedInCycle: $completedInCycle, isCycleComplete: $isCycleComplete)';
}


}

/// @nodoc
abstract mixin class _$CompletedCopyWith<$Res> implements $CountdownStateCopyWith<$Res> {
  factory _$CompletedCopyWith(_Completed value, $Res Function(_Completed) _then) = __$CompletedCopyWithImpl;
@override @useResult
$Res call({
 CountdownConfig config, TimerPhase completedPhase, int completedInCycle, bool isCycleComplete
});




}
/// @nodoc
class __$CompletedCopyWithImpl<$Res>
    implements _$CompletedCopyWith<$Res> {
  __$CompletedCopyWithImpl(this._self, this._then);

  final _Completed _self;
  final $Res Function(_Completed) _then;

/// Create a copy of CountdownState
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? config = null,Object? completedPhase = null,Object? completedInCycle = null,Object? isCycleComplete = null,}) {
  return _then(_Completed(
config: null == config ? _self.config : config // ignore: cast_nullable_to_non_nullable
as CountdownConfig,completedPhase: null == completedPhase ? _self.completedPhase : completedPhase // ignore: cast_nullable_to_non_nullable
as TimerPhase,completedInCycle: null == completedInCycle ? _self.completedInCycle : completedInCycle // ignore: cast_nullable_to_non_nullable
as int,isCycleComplete: null == isCycleComplete ? _self.isCycleComplete : isCycleComplete // ignore: cast_nullable_to_non_nullable
as bool,
  ));
}


}

/// @nodoc


class _Running extends CountdownState {
  const _Running({required this.config, required this.phase, required this.endTime, required this.remainingFocusCycles, this.totalSeconds}): super._();
  

@override final  CountdownConfig config;
 final  TimerPhase phase;
 final  DateTime endTime;
 final  int remainingFocusCycles;
/// How long the whole phase is, set when it starts: the settings can
/// change under it, and a rest is as long as what was saved. Read it through [phaseTotalSeconds].
 final  int? totalSeconds;

/// Create a copy of CountdownState
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$RunningCopyWith<_Running> get copyWith => __$RunningCopyWithImpl<_Running>(this, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is _Running&&(identical(other.config, config) || other.config == config)&&(identical(other.phase, phase) || other.phase == phase)&&(identical(other.endTime, endTime) || other.endTime == endTime)&&(identical(other.remainingFocusCycles, remainingFocusCycles) || other.remainingFocusCycles == remainingFocusCycles)&&(identical(other.totalSeconds, totalSeconds) || other.totalSeconds == totalSeconds));
}


@override
int get hashCode => Object.hash(runtimeType,config,phase,endTime,remainingFocusCycles,totalSeconds);

@override
String toString() {
  return 'CountdownState.running(config: $config, phase: $phase, endTime: $endTime, remainingFocusCycles: $remainingFocusCycles, totalSeconds: $totalSeconds)';
}


}

/// @nodoc
abstract mixin class _$RunningCopyWith<$Res> implements $CountdownStateCopyWith<$Res> {
  factory _$RunningCopyWith(_Running value, $Res Function(_Running) _then) = __$RunningCopyWithImpl;
@override @useResult
$Res call({
 CountdownConfig config, TimerPhase phase, DateTime endTime, int remainingFocusCycles, int? totalSeconds
});




}
/// @nodoc
class __$RunningCopyWithImpl<$Res>
    implements _$RunningCopyWith<$Res> {
  __$RunningCopyWithImpl(this._self, this._then);

  final _Running _self;
  final $Res Function(_Running) _then;

/// Create a copy of CountdownState
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? config = null,Object? phase = null,Object? endTime = null,Object? remainingFocusCycles = null,Object? totalSeconds = freezed,}) {
  return _then(_Running(
config: null == config ? _self.config : config // ignore: cast_nullable_to_non_nullable
as CountdownConfig,phase: null == phase ? _self.phase : phase // ignore: cast_nullable_to_non_nullable
as TimerPhase,endTime: null == endTime ? _self.endTime : endTime // ignore: cast_nullable_to_non_nullable
as DateTime,remainingFocusCycles: null == remainingFocusCycles ? _self.remainingFocusCycles : remainingFocusCycles // ignore: cast_nullable_to_non_nullable
as int,totalSeconds: freezed == totalSeconds ? _self.totalSeconds : totalSeconds // ignore: cast_nullable_to_non_nullable
as int?,
  ));
}


}

/// @nodoc


class _Paused extends CountdownState {
  const _Paused({required this.config, required this.phase, required this.remainingSeconds, required this.remainingFocusCycles, this.totalSeconds}): super._();
  

@override final  CountdownConfig config;
 final  TimerPhase phase;
 final  int remainingSeconds;
 final  int remainingFocusCycles;
/// See the running state's.
 final  int? totalSeconds;

/// Create a copy of CountdownState
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$PausedCopyWith<_Paused> get copyWith => __$PausedCopyWithImpl<_Paused>(this, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is _Paused&&(identical(other.config, config) || other.config == config)&&(identical(other.phase, phase) || other.phase == phase)&&(identical(other.remainingSeconds, remainingSeconds) || other.remainingSeconds == remainingSeconds)&&(identical(other.remainingFocusCycles, remainingFocusCycles) || other.remainingFocusCycles == remainingFocusCycles)&&(identical(other.totalSeconds, totalSeconds) || other.totalSeconds == totalSeconds));
}


@override
int get hashCode => Object.hash(runtimeType,config,phase,remainingSeconds,remainingFocusCycles,totalSeconds);

@override
String toString() {
  return 'CountdownState.paused(config: $config, phase: $phase, remainingSeconds: $remainingSeconds, remainingFocusCycles: $remainingFocusCycles, totalSeconds: $totalSeconds)';
}


}

/// @nodoc
abstract mixin class _$PausedCopyWith<$Res> implements $CountdownStateCopyWith<$Res> {
  factory _$PausedCopyWith(_Paused value, $Res Function(_Paused) _then) = __$PausedCopyWithImpl;
@override @useResult
$Res call({
 CountdownConfig config, TimerPhase phase, int remainingSeconds, int remainingFocusCycles, int? totalSeconds
});




}
/// @nodoc
class __$PausedCopyWithImpl<$Res>
    implements _$PausedCopyWith<$Res> {
  __$PausedCopyWithImpl(this._self, this._then);

  final _Paused _self;
  final $Res Function(_Paused) _then;

/// Create a copy of CountdownState
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? config = null,Object? phase = null,Object? remainingSeconds = null,Object? remainingFocusCycles = null,Object? totalSeconds = freezed,}) {
  return _then(_Paused(
config: null == config ? _self.config : config // ignore: cast_nullable_to_non_nullable
as CountdownConfig,phase: null == phase ? _self.phase : phase // ignore: cast_nullable_to_non_nullable
as TimerPhase,remainingSeconds: null == remainingSeconds ? _self.remainingSeconds : remainingSeconds // ignore: cast_nullable_to_non_nullable
as int,remainingFocusCycles: null == remainingFocusCycles ? _self.remainingFocusCycles : remainingFocusCycles // ignore: cast_nullable_to_non_nullable
as int,totalSeconds: freezed == totalSeconds ? _self.totalSeconds : totalSeconds // ignore: cast_nullable_to_non_nullable
as int?,
  ));
}


}

// dart format on
