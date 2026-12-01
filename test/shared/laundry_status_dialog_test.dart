import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:washer/core/enums/laundry_machine_type.dart';
import 'package:washer/features/reservation/data/models/local/active_reservation_model.dart';
import 'package:washer/features/reservation/presentation/providers/reservation_status_provider.dart';
import 'package:washer/shared/ui/dialog/laundry_status_dialog.dart';

class _EmptyActiveReservationNotifier extends ActiveReservationNotifier {
  @override
  Future<List<ActiveReservationModel>> build() async => const [];
}

/// 완료 예정 시각이 없는 기기의 현황 다이얼로그를 띄운다.
Future<void> _pumpDialog(WidgetTester tester, {required bool isUsed}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        activeReservationProvider.overrideWith(
          _EmptyActiveReservationNotifier.new,
        ),
        clockProvider.overrideWith((ref) => const Stream<DateTime>.empty()),
      ],
      child: ScreenUtilInit(
        designSize: const Size(412, 917),
        // 테스트 환경에서 ink sparkle 셰이더를 로드하지 못하므로 스플래시를 끈다.
        builder: (_, __) => MaterialApp(
          theme: ThemeData(splashFactory: NoSplash.splashFactory),
          home: Scaffold(
            body: LaundryStatusDialog(
              machineType: LaundryMachineType.washer,
              machineName: 'Washer-3F-L1',
              machineId: 1,
              isUsed: isUsed,
              roomNumber: '301',
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
}

void main() {
  testWidgets('사용 가능한 기기의 특이사항은 분석중이 아니라 없음이다', (tester) async {
    await _pumpDialog(tester, isUsed: false);

    expect(find.text('사용 가능'), findsOneWidget);
    expect(find.text('없음'), findsOneWidget);
    expect(find.text('분석중'), findsNothing);
  });

  testWidgets('사용 중인데 완료 예정 시각이 없으면 특이사항은 분석중이다', (tester) async {
    await _pumpDialog(tester, isUsed: true);

    expect(find.text('분석중'), findsOneWidget);
  });
}
