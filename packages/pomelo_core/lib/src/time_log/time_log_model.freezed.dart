// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'time_log_model.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// dart format off
T _$identity<T>(T value) => value;

/// @nodoc
mixin _$TimeLogModel {

 String get id; String? get taskId;/// All [TimeLogModel] entries produced within a single Pomodoro share the
/// same [sessionId]. Null on legacy entries written before this field was
/// introduced — stats fall back to [id] for those.
 String? get sessionId;/// The goal this time went to when no task of it was active. Null for time logged against a task, or none.
 String? get goalId; DateTime get startedAt; DateTime get endedAt; String get notes;
/// Create a copy of TimeLogModel
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$TimeLogModelCopyWith<TimeLogModel> get copyWith => _$TimeLogModelCopyWithImpl<TimeLogModel>(this as TimeLogModel, _$identity);

  /// Serializes this TimeLogModel to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is TimeLogModel&&(identical(other.id, id) || other.id == id)&&(identical(other.taskId, taskId) || other.taskId == taskId)&&(identical(other.sessionId, sessionId) || other.sessionId == sessionId)&&(identical(other.goalId, goalId) || other.goalId == goalId)&&(identical(other.startedAt, startedAt) || other.startedAt == startedAt)&&(identical(other.endedAt, endedAt) || other.endedAt == endedAt)&&(identical(other.notes, notes) || other.notes == notes));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode => Object.hash(runtimeType,id,taskId,sessionId,goalId,startedAt,endedAt,notes);

@override
String toString() {
  return 'TimeLogModel(id: $id, taskId: $taskId, sessionId: $sessionId, goalId: $goalId, startedAt: $startedAt, endedAt: $endedAt, notes: $notes)';
}


}

/// @nodoc
abstract mixin class $TimeLogModelCopyWith<$Res>  {
  factory $TimeLogModelCopyWith(TimeLogModel value, $Res Function(TimeLogModel) _then) = _$TimeLogModelCopyWithImpl;
@useResult
$Res call({
 String id, String? taskId, String? sessionId, String? goalId, DateTime startedAt, DateTime endedAt, String notes
});




}
/// @nodoc
class _$TimeLogModelCopyWithImpl<$Res>
    implements $TimeLogModelCopyWith<$Res> {
  _$TimeLogModelCopyWithImpl(this._self, this._then);

  final TimeLogModel _self;
  final $Res Function(TimeLogModel) _then;

/// Create a copy of TimeLogModel
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? id = null,Object? taskId = freezed,Object? sessionId = freezed,Object? goalId = freezed,Object? startedAt = null,Object? endedAt = null,Object? notes = null,}) {
  return _then(_self.copyWith(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,taskId: freezed == taskId ? _self.taskId : taskId // ignore: cast_nullable_to_non_nullable
as String?,sessionId: freezed == sessionId ? _self.sessionId : sessionId // ignore: cast_nullable_to_non_nullable
as String?,goalId: freezed == goalId ? _self.goalId : goalId // ignore: cast_nullable_to_non_nullable
as String?,startedAt: null == startedAt ? _self.startedAt : startedAt // ignore: cast_nullable_to_non_nullable
as DateTime,endedAt: null == endedAt ? _self.endedAt : endedAt // ignore: cast_nullable_to_non_nullable
as DateTime,notes: null == notes ? _self.notes : notes // ignore: cast_nullable_to_non_nullable
as String,
  ));
}

}


/// Adds pattern-matching-related methods to [TimeLogModel].
extension TimeLogModelPatterns on TimeLogModel {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _TimeLogModel value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _TimeLogModel() when $default != null:
return $default(_that);case _:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _TimeLogModel value)  $default,){
final _that = this;
switch (_that) {
case _TimeLogModel():
return $default(_that);case _:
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _TimeLogModel value)?  $default,){
final _that = this;
switch (_that) {
case _TimeLogModel() when $default != null:
return $default(_that);case _:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String id,  String? taskId,  String? sessionId,  String? goalId,  DateTime startedAt,  DateTime endedAt,  String notes)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _TimeLogModel() when $default != null:
return $default(_that.id,_that.taskId,_that.sessionId,_that.goalId,_that.startedAt,_that.endedAt,_that.notes);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String id,  String? taskId,  String? sessionId,  String? goalId,  DateTime startedAt,  DateTime endedAt,  String notes)  $default,) {final _that = this;
switch (_that) {
case _TimeLogModel():
return $default(_that.id,_that.taskId,_that.sessionId,_that.goalId,_that.startedAt,_that.endedAt,_that.notes);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String id,  String? taskId,  String? sessionId,  String? goalId,  DateTime startedAt,  DateTime endedAt,  String notes)?  $default,) {final _that = this;
switch (_that) {
case _TimeLogModel() when $default != null:
return $default(_that.id,_that.taskId,_that.sessionId,_that.goalId,_that.startedAt,_that.endedAt,_that.notes);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _TimeLogModel extends TimeLogModel {
  const _TimeLogModel({required this.id, this.taskId, this.sessionId, this.goalId, required this.startedAt, required this.endedAt, this.notes = ''}): super._();
  factory _TimeLogModel.fromJson(Map<String, dynamic> json) => _$TimeLogModelFromJson(json);

@override final  String id;
@override final  String? taskId;
/// All [TimeLogModel] entries produced within a single Pomodoro share the
/// same [sessionId]. Null on legacy entries written before this field was
/// introduced — stats fall back to [id] for those.
@override final  String? sessionId;
/// The goal this time went to when no task of it was active. Null for time logged against a task, or none.
@override final  String? goalId;
@override final  DateTime startedAt;
@override final  DateTime endedAt;
@override@JsonKey() final  String notes;

/// Create a copy of TimeLogModel
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$TimeLogModelCopyWith<_TimeLogModel> get copyWith => __$TimeLogModelCopyWithImpl<_TimeLogModel>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$TimeLogModelToJson(this, );
}

@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is _TimeLogModel&&(identical(other.id, id) || other.id == id)&&(identical(other.taskId, taskId) || other.taskId == taskId)&&(identical(other.sessionId, sessionId) || other.sessionId == sessionId)&&(identical(other.goalId, goalId) || other.goalId == goalId)&&(identical(other.startedAt, startedAt) || other.startedAt == startedAt)&&(identical(other.endedAt, endedAt) || other.endedAt == endedAt)&&(identical(other.notes, notes) || other.notes == notes));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode => Object.hash(runtimeType,id,taskId,sessionId,goalId,startedAt,endedAt,notes);

@override
String toString() {
  return 'TimeLogModel(id: $id, taskId: $taskId, sessionId: $sessionId, goalId: $goalId, startedAt: $startedAt, endedAt: $endedAt, notes: $notes)';
}


}

/// @nodoc
abstract mixin class _$TimeLogModelCopyWith<$Res> implements $TimeLogModelCopyWith<$Res> {
  factory _$TimeLogModelCopyWith(_TimeLogModel value, $Res Function(_TimeLogModel) _then) = __$TimeLogModelCopyWithImpl;
@override @useResult
$Res call({
 String id, String? taskId, String? sessionId, String? goalId, DateTime startedAt, DateTime endedAt, String notes
});




}
/// @nodoc
class __$TimeLogModelCopyWithImpl<$Res>
    implements _$TimeLogModelCopyWith<$Res> {
  __$TimeLogModelCopyWithImpl(this._self, this._then);

  final _TimeLogModel _self;
  final $Res Function(_TimeLogModel) _then;

/// Create a copy of TimeLogModel
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? id = null,Object? taskId = freezed,Object? sessionId = freezed,Object? goalId = freezed,Object? startedAt = null,Object? endedAt = null,Object? notes = null,}) {
  return _then(_TimeLogModel(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,taskId: freezed == taskId ? _self.taskId : taskId // ignore: cast_nullable_to_non_nullable
as String?,sessionId: freezed == sessionId ? _self.sessionId : sessionId // ignore: cast_nullable_to_non_nullable
as String?,goalId: freezed == goalId ? _self.goalId : goalId // ignore: cast_nullable_to_non_nullable
as String?,startedAt: null == startedAt ? _self.startedAt : startedAt // ignore: cast_nullable_to_non_nullable
as DateTime,endedAt: null == endedAt ? _self.endedAt : endedAt // ignore: cast_nullable_to_non_nullable
as DateTime,notes: null == notes ? _self.notes : notes // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

// dart format on
