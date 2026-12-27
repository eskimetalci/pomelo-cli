// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'time_log_model.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_TimeLogModel _$TimeLogModelFromJson(Map<String, dynamic> json) =>
    _TimeLogModel(
      id: json['id'] as String,
      taskId: json['taskId'] as String?,
      sessionId: json['sessionId'] as String?,
      goalId: json['goalId'] as String?,
      startedAt: DateTime.parse(json['startedAt'] as String),
      endedAt: DateTime.parse(json['endedAt'] as String),
      notes: json['notes'] as String? ?? '',
    );

Map<String, dynamic> _$TimeLogModelToJson(_TimeLogModel instance) =>
    <String, dynamic>{
      'id': instance.id,
      'taskId': instance.taskId,
      'sessionId': instance.sessionId,
      'goalId': instance.goalId,
      'startedAt': instance.startedAt.toIso8601String(),
      'endedAt': instance.endedAt.toIso8601String(),
      'notes': instance.notes,
    };
