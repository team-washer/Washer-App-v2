import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:washer/features/alarm/data/models/local/alarm_model.dart';

part 'alarm_state.freezed.dart';

/// 알람 목록 조회 진행 상태
enum AlarmStatus { initial, loading, success, error }

/// 알림 화면의 상태 (조회 상태, 알람 목록, 오류 메시지, 마지막 확인 알림 ID)
@freezed
abstract class AlarmState with _$AlarmState {
  const AlarmState._();

  const factory AlarmState({
    @Default(AlarmStatus.initial) AlarmStatus status,
    @Default([]) List<AlarmModel> alarms,
    String? errorMessage,

    /// 마지막으로 확인한 알림 ID. 한 번도 확인하지 않았으면 null.
    int? lastSeenAlarmId,
  }) = _AlarmState;

  /// 확인 전 알림인지. ID가 숫자가 아니면 판단할 수 없으므로 확인한 것으로 본다.
  bool isUnread(AlarmModel alarm) {
    final id = int.tryParse(alarm.id);
    if (id == null) return false;
    final lastSeen = lastSeenAlarmId;
    return lastSeen == null || id > lastSeen;
  }

  /// 확인 전 알림이 하나라도 있는지(앱바 종 아이콘 점).
  bool get hasUnread => alarms.any(isUnread);

  /// 목록에서 가장 큰 숫자 ID. 숫자 ID가 없으면 null.
  int? get latestAlarmId {
    int? latest;
    for (final alarm in alarms) {
      final id = int.tryParse(alarm.id);
      if (id != null && (latest == null || id > latest)) {
        latest = id;
      }
    }
    return latest;
  }
}
