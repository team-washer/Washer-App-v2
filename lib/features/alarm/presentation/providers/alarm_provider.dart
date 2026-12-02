import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:washer/core/network/error.dart';
import 'package:washer/core/network/session_generation_provider.dart';
import 'package:washer/features/alarm/data/data_sources/alarm_read_store.dart';
import 'package:washer/features/alarm/data/repositories/alarm_repository.dart';
import 'package:washer/features/alarm/presentation/states/alarm_state.dart';

/// 알람 목록 조회와 화면 이탈 시 확인 처리를 담당하는 Notifier.
class AlarmNotifier extends Notifier<AlarmState> {
  // 한 번 로드된 뒤에는 force 없이 다시 조회하지 않기 위한 플래그
  bool _hasLoaded = false;

  // 기기에 저장된 마지막 확인 ID를 이번 세션에서 이미 읽었는지
  bool _hasReadLastSeen = false;

  // 가장 최근에 시작한 조회 번호. 늦게 도착한 이전 조회의 응답은 버린다.
  int _requestId = 0;

  // 화면을 떠날 때마다 증가한다. 떠나기 전에 시작한 조회가 늦게 성공해도
  // 초기화한 로드 플래그를 다시 세우지 않게 하기 위한 값이다.
  int _leaveCount = 0;

  @override
  AlarmState build() {
    // 세션이 바뀌면 이전 사용자의 알림과 로드 플래그를 비워 새로 조회하게 한다.
    ref.listen(sessionGenerationProvider, (_, _) {
      _hasLoaded = false;
      _hasReadLastSeen = false;
      state = const AlarmState();
    });
    return const AlarmState();
  }

  /// 알람 목록을 불러온다. 이미 로드됐다면 [force]가 true일 때만 다시 조회한다.
  Future<void> fetchAlarmList({bool force = false}) async {
    if (_hasLoaded && !force) {
      return;
    }

    await _loadAlarmList();
  }

  Future<void> _loadAlarmList() async {
    final requestId = ++_requestId;
    final leaveCount = _leaveCount;
    state = state.copyWith(
      status: AlarmStatus.loading,
      errorMessage: null,
    );

    final session = ref.read(sessionGenerationProvider);
    final readLastSeen = !_hasReadLastSeen;
    final lastSeenFuture = readLastSeen
        ? ref.read(alarmReadStoreProvider).readLastSeenId()
        : Future<int?>.value(state.lastSeenAlarmId);
    final result = await guardApiCall(
      () => ref.read(alarmRepositoryProvider).fetchAlarms(),
      logName: 'AlarmNotifier',
    );
    final storedLastSeen = await lastSeenFuture;

    // 조회 중에 세션이 바뀌었으면 이전 사용자의 응답을 반영하지 않는다.
    if (ref.read(sessionGenerationProvider) != session) {
      return;
    }

    // 저장값을 읽는 사이 화면 이탈로 확인 ID가 더 커졌으면 그 값을 유지한다.
    final lastSeen = _maxOrNull(storedLastSeen, state.lastSeenAlarmId);
    if (readLastSeen) {
      _hasReadLastSeen = true;
    }

    // 더 최신 조회가 시작됐으면 이 응답으로 목록을 덮지 않는다.
    if (requestId != _requestId) {
      state = state.copyWith(lastSeenAlarmId: lastSeen);
      return;
    }

    switch (result) {
      case ResultSuccess(:final value):
        // 조회 중에 화면을 떠났으면 다음 진입에서 다시 조회하도록 플래그는 두지 않는다.
        if (leaveCount == _leaveCount) {
          _hasLoaded = true;
        }
        state = state.copyWith(
          status: AlarmStatus.success,
          alarms: value,
          errorMessage: null,
          lastSeenAlarmId: lastSeen,
        );
      case ResultFailure(:final error):
        state = state.copyWith(
          status: AlarmStatus.error,
          errorMessage: error.message,
          lastSeenAlarmId: lastSeen,
        );
    }
  }

  /// 알림 화면을 벗어날 때 지금 보이는 알림을 모두 '확인함'으로 기록한다.
  ///
  /// 서버 알림은 지우지 않는다(기록 유지). 다음 진입에서는 그 사이 생긴 알림을
  /// 보여주도록 목록을 다시 조회한다.
  ///
  /// 위젯 dispose(트리 정리 중)에서 호출되므로 state는 저장소 쓰기를 기다린 뒤에
  /// 바꾼다. 트리 정리 중에 동기적으로 바꾸면 Riverpod이 예외를 던져 저장까지 건너뛴다.
  Future<void> markAllSeenOnLeave() async {
    _leaveCount++;
    _hasLoaded = false;

    final latest = state.latestAlarmId;
    final lastSeen = state.lastSeenAlarmId;
    if (latest == null || (lastSeen != null && lastSeen >= latest)) {
      return;
    }

    final session = ref.read(sessionGenerationProvider);
    await ref.read(alarmReadStoreProvider).writeLastSeenId(latest);

    // 저장하는 사이 세션이 바뀌었으면 새 세션의 상태를 건드리지 않는다.
    if (ref.read(sessionGenerationProvider) != session) {
      return;
    }
    final current = state.lastSeenAlarmId;
    if (current == null || current < latest) {
      state = state.copyWith(lastSeenAlarmId: latest);
    }
  }

  static int? _maxOrNull(int? a, int? b) {
    if (a == null) return b;
    if (b == null) return a;
    return a > b ? a : b;
  }
}

final alarmProvider = NotifierProvider<AlarmNotifier, AlarmState>(
  AlarmNotifier.new,
);
