import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:washer/features/alarm/data/data_sources/alarm_read_store.dart';
import 'package:washer/features/alarm/data/models/alarm_type.dart';
import 'package:washer/features/alarm/data/models/local/alarm_model.dart';
import 'package:washer/features/alarm/data/repositories/alarm_repository.dart';
import 'package:washer/features/alarm/presentation/providers/alarm_provider.dart';
import 'package:washer/features/alarm/presentation/widgets/alarm_list.dart';

class _FakeAlarmRepository extends Fake implements AlarmRepository {
  @override
  Future<List<AlarmModel>> fetchAlarms() async => const [
    AlarmModel(
      id: '3',
      status: AlarmType.COMPLETION,
      time: '2026-10-04T21:00:00',
      description: '세탁이 완료되었습니다.',
    ),
  ];
}

class _FakeAlarmReadStore extends Fake implements AlarmReadStore {
  int? stored;

  @override
  Future<int?> readLastSeenId() async => stored;

  @override
  Future<void> writeLastSeenId(int id) async {
    stored = id;
  }
}

void main() {
  // 화면 이탈(dispose)은 위젯 트리 정리 중에 일어난다. 이때 provider 상태를
  // 동기적으로 바꾸면 Riverpod이 예외를 던져 확인 기록이 저장되지 않았다.
  testWidgets('알림 화면을 벗어나면 예외 없이 확인 기록을 저장하고 뱃지를 끈다', (tester) async {
    final readStore = _FakeAlarmReadStore();
    final container = ProviderContainer(
      overrides: [
        alarmRepositoryProvider.overrideWithValue(_FakeAlarmRepository()),
        alarmReadStoreProvider.overrideWithValue(readStore),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: ScreenUtilInit(
          designSize: const Size(412, 917),
          builder: (_, __) => const MaterialApp(
            home: Scaffold(body: AlarmList()),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(container.read(alarmProvider).hasUnread, isTrue);

    // 알림 화면을 트리에서 제거한다(화면 이탈).
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: SizedBox()),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(readStore.stored, 3);
    expect(container.read(alarmProvider).hasUnread, isFalse);
  });
}
