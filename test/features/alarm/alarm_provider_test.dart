import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:washer/core/network/session_generation_provider.dart';
import 'package:washer/core/notifications/fcm_sync_trigger.dart';
import 'package:washer/features/alarm/data/data_sources/alarm_read_store.dart';
import 'package:washer/features/alarm/data/models/alarm_type.dart';
import 'package:washer/features/alarm/data/models/local/alarm_model.dart';
import 'package:washer/features/alarm/data/repositories/alarm_repository.dart';
import 'package:washer/features/alarm/presentation/providers/alarm_provider.dart';
import 'package:washer/features/alarm/presentation/states/alarm_state.dart';

/// 서버의 알림 목록을 테스트가 직접 바꾸고, 조회·삭제 호출 횟수를 세는 fake.
///
/// [fetchGate]가 있으면 다음 조회 한 번의 응답 전달만 늦춘다.
class _FakeAlarmRepository implements AlarmRepository {
  var serverAlarms = <AlarmModel>[];
  var fetchCount = 0;
  var deleteCount = 0;
  Completer<void>? fetchGate;

  @override
  Future<List<AlarmModel>> fetchAlarms() async {
    fetchCount++;
    final snapshot = List.of(serverAlarms);
    final gate = fetchGate;
    fetchGate = null;
    if (gate != null) {
      await gate.future;
    }
    return snapshot;
  }

  @override
  Future<void> deleteAllNotifications() async {
    deleteCount++;
    serverAlarms = [];
  }

  @override
  void enableFcmRegistration() {}

  @override
  void enableFcmRegistrationForExistingSession() {}

  @override
  void disableFcmRegistration({bool blockUntilLogin = false}) {}

  @override
  Future<void> registerCurrentFcmToken({
    FcmSyncTrigger trigger = FcmSyncTrigger.manual,
  }) async {}

  @override
  Future<void> registerFcmToken(
    String fcmToken, {
    FcmSyncTrigger trigger = FcmSyncTrigger.tokenRefresh,
    bool forceServerSync = false,
  }) async {}

  @override
  Future<void> deleteFcmToken() async {}

  @override
  void dispose() {}
}

/// 기기 저장소 대신 메모리에 마지막 확인 ID를 두는 fake.
class _FakeAlarmReadStore implements AlarmReadStore {
  int? stored;
  var writeCount = 0;

  @override
  Future<int?> readLastSeenId() async => stored;

  @override
  Future<void> writeLastSeenId(int id) async {
    writeCount++;
    stored = id;
  }

  @override
  Future<void> clear() async {
    stored = null;
  }
}

AlarmModel _alarm(String id) => AlarmModel(
  id: id,
  status: AlarmType.COMPLETION,
  time: '2026-10-04T21:00:00',
  description: '세탁이 완료되었습니다.',
);

void main() {
  late _FakeAlarmRepository repository;
  late _FakeAlarmReadStore readStore;
  late ProviderContainer container;

  setUp(() {
    repository = _FakeAlarmRepository();
    readStore = _FakeAlarmReadStore();
    container = ProviderContainer(
      overrides: [
        alarmRepositoryProvider.overrideWithValue(repository),
        alarmReadStoreProvider.overrideWithValue(readStore),
      ],
    );
    addTearDown(container.dispose);
  });

  AlarmState currentState() => container.read(alarmProvider);

  /// MainShell 종 아이콘 점과 같은 기준(확인 전 알림이 있으면 표시)
  bool hasBadge() => currentState().hasUnread;

  group('AlarmNotifier 알림 기록 유지', () {
    test('알림이 있던 화면을 떠나도 서버 알림을 삭제하지 않는다', () async {
      final notifier = container.read(alarmProvider.notifier);
      repository.serverAlarms = [_alarm('1')];

      await notifier.fetchAlarmList();
      await notifier.markAllSeenOnLeave();

      expect(repository.deleteCount, 0);
      expect(currentState().alarms, [_alarm('1')]);
    });

    test('화면을 떠났다가 다시 들어오면 이전 기록과 새 알림을 함께 보여준다', () async {
      final notifier = container.read(alarmProvider.notifier);
      repository.serverAlarms = [_alarm('1')];
      await notifier.fetchAlarmList();
      await notifier.markAllSeenOnLeave();

      repository.serverAlarms = [_alarm('1'), _alarm('2')];
      await notifier.fetchAlarmList();

      expect(repository.fetchCount, 2);
      expect(currentState().alarms, [_alarm('1'), _alarm('2')]);
    });

    test('화면을 떠나기 전에는 force 없이 다시 조회하지 않는다', () async {
      final notifier = container.read(alarmProvider.notifier);

      await notifier.fetchAlarmList();
      await notifier.fetchAlarmList();

      expect(repository.fetchCount, 1);
    });
  });

  group('AlarmNotifier 확인 전·후 구분', () {
    test('한 번도 확인하지 않은 알림은 확인 전이고, 화면을 떠나면 확인함이 된다', () async {
      final notifier = container.read(alarmProvider.notifier);
      repository.serverAlarms = [_alarm('1'), _alarm('2')];

      await notifier.fetchAlarmList();
      expect(currentState().isUnread(_alarm('1')), isTrue);
      expect(currentState().isUnread(_alarm('2')), isTrue);
      expect(hasBadge(), isTrue);

      await notifier.markAllSeenOnLeave();

      expect(currentState().isUnread(_alarm('1')), isFalse);
      expect(currentState().isUnread(_alarm('2')), isFalse);
      expect(hasBadge(), isFalse);
      expect(readStore.stored, 2);
    });

    test('확인한 뒤 새로 생긴 알림만 확인 전으로 표시한다', () async {
      final notifier = container.read(alarmProvider.notifier);
      repository.serverAlarms = [_alarm('1')];
      await notifier.fetchAlarmList();
      await notifier.markAllSeenOnLeave();

      repository.serverAlarms = [_alarm('1'), _alarm('2')];
      await notifier.fetchAlarmList();

      expect(currentState().isUnread(_alarm('1')), isFalse);
      expect(currentState().isUnread(_alarm('2')), isTrue);
      expect(hasBadge(), isTrue);
    });

    test('기기에 저장된 확인 ID를 읽어 이전에 본 알림은 확인함으로 표시한다', () async {
      readStore.stored = 5;
      final notifier = container.read(alarmProvider.notifier);
      repository.serverAlarms = [_alarm('5'), _alarm('6')];

      await notifier.fetchAlarmList();

      expect(currentState().lastSeenAlarmId, 5);
      expect(currentState().isUnread(_alarm('5')), isFalse);
      expect(currentState().isUnread(_alarm('6')), isTrue);
    });

    test('이미 모두 확인한 상태로 떠나면 저장소에 다시 쓰지 않는다', () async {
      readStore.stored = 3;
      final notifier = container.read(alarmProvider.notifier);
      repository.serverAlarms = [_alarm('3')];

      await notifier.fetchAlarmList();
      await notifier.markAllSeenOnLeave();

      expect(readStore.writeCount, 0);
      expect(hasBadge(), isFalse);
    });

    test('숫자가 아닌 ID의 알림은 확인 전으로 보지 않는다', () async {
      final notifier = container.read(alarmProvider.notifier);
      repository.serverAlarms = [_alarm('abc')];

      await notifier.fetchAlarmList();

      expect(currentState().isUnread(_alarm('abc')), isFalse);
      expect(hasBadge(), isFalse);
    });

    test('떠나기 전에 시작한 조회가 늦게 오면 그 사이 생긴 알림은 확인 전으로 남는다', () async {
      final notifier = container.read(alarmProvider.notifier);
      repository.serverAlarms = [_alarm('1')];
      await notifier.fetchAlarmList();

      final gate = Completer<void>();
      repository.fetchGate = gate;
      repository.serverAlarms = [_alarm('1'), _alarm('2')];
      final refresh = notifier.fetchAlarmList(force: true);
      await _settle();

      // 사용자는 1번까지만 보고 떠난다.
      await notifier.markAllSeenOnLeave();
      expect(readStore.stored, 1);

      gate.complete();
      await refresh;

      expect(currentState().alarms, [_alarm('1'), _alarm('2')]);
      expect(currentState().isUnread(_alarm('1')), isFalse);
      expect(currentState().isUnread(_alarm('2')), isTrue);
      expect(hasBadge(), isTrue);
    });

    test('세션이 바뀌면 확인 ID를 저장소에서 다시 읽는다', () async {
      readStore.stored = 1;
      final notifier = container.read(alarmProvider.notifier);
      repository.serverAlarms = [_alarm('1')];
      await notifier.fetchAlarmList();
      expect(currentState().lastSeenAlarmId, 1);

      container.read(sessionGenerationProvider.notifier).advance();
      expect(currentState(), const AlarmState());

      // 로그아웃으로 저장값이 지워진 뒤 새 사용자가 조회한다.
      readStore.stored = null;
      await notifier.fetchAlarmList();

      expect(currentState().lastSeenAlarmId, isNull);
      expect(hasBadge(), isTrue);
    });
  });
}

/// 대기 중인 비동기 작업이 진행될 기회를 준다.
Future<void> _settle() async {
  for (var i = 0; i < 10; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}
