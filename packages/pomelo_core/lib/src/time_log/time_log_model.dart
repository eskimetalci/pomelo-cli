import 'package:freezed_annotation/freezed_annotation.dart';

part 'time_log_model.freezed.dart';
part 'time_log_model.g.dart';

@freezed
abstract class TimeLogModel with _$TimeLogModel {
  const factory TimeLogModel({
    required String id,
    String? taskId,

    /// All [TimeLogModel] entries produced within a single Pomodoro share the
    /// same [sessionId]. Null on legacy entries written before this field was
    /// introduced — stats fall back to [id] for those.
    String? sessionId,

    /// The goal this time went to when no task of it was active. Null for time logged against a task, or none.
    String? goalId,
    required DateTime startedAt,
    required DateTime endedAt,
    @Default('') String notes,
  }) = _TimeLogModel;

  const TimeLogModel._();

  factory TimeLogModel.fromJson(Map<String, dynamic> json) =>
      _$TimeLogModelFromJson(json);

  /// Duration derived from start/end — not stored.
  int get durationSeconds => endedAt.difference(startedAt).inSeconds;
}
