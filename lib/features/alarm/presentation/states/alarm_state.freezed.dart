// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'alarm_state.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// dart format off
T _$identity<T>(T value) => value;
/// @nodoc
mixin _$AlarmState {

 AlarmStatus get status; List<AlarmModel> get alarms; String? get errorMessage;/// 마지막으로 확인한 알림 ID. 한 번도 확인하지 않았으면 null.
 int? get lastSeenAlarmId;
/// Create a copy of AlarmState
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$AlarmStateCopyWith<AlarmState> get copyWith => _$AlarmStateCopyWithImpl<AlarmState>(this as AlarmState, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is AlarmState&&(identical(other.status, status) || other.status == status)&&const DeepCollectionEquality().equals(other.alarms, alarms)&&(identical(other.errorMessage, errorMessage) || other.errorMessage == errorMessage)&&(identical(other.lastSeenAlarmId, lastSeenAlarmId) || other.lastSeenAlarmId == lastSeenAlarmId));
}


@override
int get hashCode => Object.hash(runtimeType,status,const DeepCollectionEquality().hash(alarms),errorMessage,lastSeenAlarmId);

@override
String toString() {
  return 'AlarmState(status: $status, alarms: $alarms, errorMessage: $errorMessage, lastSeenAlarmId: $lastSeenAlarmId)';
}


}

/// @nodoc
abstract mixin class $AlarmStateCopyWith<$Res>  {
  factory $AlarmStateCopyWith(AlarmState value, $Res Function(AlarmState) _then) = _$AlarmStateCopyWithImpl;
@useResult
$Res call({
 AlarmStatus status, List<AlarmModel> alarms, String? errorMessage, int? lastSeenAlarmId
});




}
/// @nodoc
class _$AlarmStateCopyWithImpl<$Res>
    implements $AlarmStateCopyWith<$Res> {
  _$AlarmStateCopyWithImpl(this._self, this._then);

  final AlarmState _self;
  final $Res Function(AlarmState) _then;

/// Create a copy of AlarmState
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? status = null,Object? alarms = null,Object? errorMessage = freezed,Object? lastSeenAlarmId = freezed,}) {
  return _then(_self.copyWith(
status: null == status ? _self.status : status // ignore: cast_nullable_to_non_nullable
as AlarmStatus,alarms: null == alarms ? _self.alarms : alarms // ignore: cast_nullable_to_non_nullable
as List<AlarmModel>,errorMessage: freezed == errorMessage ? _self.errorMessage : errorMessage // ignore: cast_nullable_to_non_nullable
as String?,lastSeenAlarmId: freezed == lastSeenAlarmId ? _self.lastSeenAlarmId : lastSeenAlarmId // ignore: cast_nullable_to_non_nullable
as int?,
  ));
}

}


/// Adds pattern-matching-related methods to [AlarmState].
extension AlarmStatePatterns on AlarmState {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _AlarmState value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _AlarmState() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _AlarmState value)  $default,){
final _that = this;
switch (_that) {
case _AlarmState():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _AlarmState value)?  $default,){
final _that = this;
switch (_that) {
case _AlarmState() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( AlarmStatus status,  List<AlarmModel> alarms,  String? errorMessage,  int? lastSeenAlarmId)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _AlarmState() when $default != null:
return $default(_that.status,_that.alarms,_that.errorMessage,_that.lastSeenAlarmId);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( AlarmStatus status,  List<AlarmModel> alarms,  String? errorMessage,  int? lastSeenAlarmId)  $default,) {final _that = this;
switch (_that) {
case _AlarmState():
return $default(_that.status,_that.alarms,_that.errorMessage,_that.lastSeenAlarmId);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( AlarmStatus status,  List<AlarmModel> alarms,  String? errorMessage,  int? lastSeenAlarmId)?  $default,) {final _that = this;
switch (_that) {
case _AlarmState() when $default != null:
return $default(_that.status,_that.alarms,_that.errorMessage,_that.lastSeenAlarmId);case _:
  return null;

}
}

}

/// @nodoc


class _AlarmState extends AlarmState {
  const _AlarmState({this.status = AlarmStatus.initial, final  List<AlarmModel> alarms = const [], this.errorMessage, this.lastSeenAlarmId}): _alarms = alarms,super._();
  

@override@JsonKey() final  AlarmStatus status;
 final  List<AlarmModel> _alarms;
@override@JsonKey() List<AlarmModel> get alarms {
  if (_alarms is EqualUnmodifiableListView) return _alarms;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_alarms);
}

@override final  String? errorMessage;
/// 마지막으로 확인한 알림 ID. 한 번도 확인하지 않았으면 null.
@override final  int? lastSeenAlarmId;

/// Create a copy of AlarmState
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$AlarmStateCopyWith<_AlarmState> get copyWith => __$AlarmStateCopyWithImpl<_AlarmState>(this, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is _AlarmState&&(identical(other.status, status) || other.status == status)&&const DeepCollectionEquality().equals(other._alarms, _alarms)&&(identical(other.errorMessage, errorMessage) || other.errorMessage == errorMessage)&&(identical(other.lastSeenAlarmId, lastSeenAlarmId) || other.lastSeenAlarmId == lastSeenAlarmId));
}


@override
int get hashCode => Object.hash(runtimeType,status,const DeepCollectionEquality().hash(_alarms),errorMessage,lastSeenAlarmId);

@override
String toString() {
  return 'AlarmState(status: $status, alarms: $alarms, errorMessage: $errorMessage, lastSeenAlarmId: $lastSeenAlarmId)';
}


}

/// @nodoc
abstract mixin class _$AlarmStateCopyWith<$Res> implements $AlarmStateCopyWith<$Res> {
  factory _$AlarmStateCopyWith(_AlarmState value, $Res Function(_AlarmState) _then) = __$AlarmStateCopyWithImpl;
@override @useResult
$Res call({
 AlarmStatus status, List<AlarmModel> alarms, String? errorMessage, int? lastSeenAlarmId
});




}
/// @nodoc
class __$AlarmStateCopyWithImpl<$Res>
    implements _$AlarmStateCopyWith<$Res> {
  __$AlarmStateCopyWithImpl(this._self, this._then);

  final _AlarmState _self;
  final $Res Function(_AlarmState) _then;

/// Create a copy of AlarmState
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? status = null,Object? alarms = null,Object? errorMessage = freezed,Object? lastSeenAlarmId = freezed,}) {
  return _then(_AlarmState(
status: null == status ? _self.status : status // ignore: cast_nullable_to_non_nullable
as AlarmStatus,alarms: null == alarms ? _self._alarms : alarms // ignore: cast_nullable_to_non_nullable
as List<AlarmModel>,errorMessage: freezed == errorMessage ? _self.errorMessage : errorMessage // ignore: cast_nullable_to_non_nullable
as String?,lastSeenAlarmId: freezed == lastSeenAlarmId ? _self.lastSeenAlarmId : lastSeenAlarmId // ignore: cast_nullable_to_non_nullable
as int?,
  ));
}


}

// dart format on
