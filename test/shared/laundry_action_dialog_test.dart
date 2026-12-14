import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:washer/core/constants/reservation_penalty_policy.dart';
import 'package:washer/core/enums/laundry_action_type.dart';
import 'package:washer/core/enums/laundry_machine_type.dart';
import 'package:washer/features/reservation/data/data_sources/remote/reservation_remote_data_source.dart';
import 'package:washer/features/reservation/data/data_sources/remote/reservation_status_remote_data_source.dart';
import 'package:washer/features/reservation/data/models/remote/cancel_reservation_response.dart';
import 'package:washer/features/reservation/presentation/providers/reservation_status_provider.dart';
import 'package:washer/features/reservation/presentation/widgets/machine_card_reserved_by_me_footer.dart';
import 'package:washer/shared/ui/dialog/laundry_action_dialog.dart';
import 'package:washer/shared/ui/dialog/laundry_dialog_actions.dart';

import '../support/mock_washer_server.dart';

const _userId = 15;
const _room = '420';

Widget _app(Widget body, {List<dynamic> overrides = const []}) => ProviderScope(
  overrides: [...overrides],
  child: ScreenUtilInit(
    designSize: const Size(412, 917),
    // 테스트 환경에서 ink sparkle 셰이더를 로드하지 못하므로 스플래시를 끈다.
    builder: (_, __) => MaterialApp(
      theme: ThemeData(splashFactory: NoSplash.splashFactory),
      home: Scaffold(body: body),
    ),
  ),
);

/// 버튼을 눌러 취소 확인 다이얼로그를 연다.
Future<void> _openDialog(
  WidgetTester tester,
  MockWasherServer server,
  int reservationId,
) async {
  await tester.pumpWidget(
    _app(
      Builder(
        builder: (context) => TextButton(
          onPressed: () => showDialog<void>(
            context: context,
            builder: (_) => Dialog(
              child: LaundryActionDialog(
                actionType: LaundryActionType.cancelReservation,
                machineId: 1,
                deviceId: 'Washer-4F-L1',
                reservationId: reservationId,
              ),
            ),
          ),
          child: const Text('열기'),
        ),
      ),
      overrides: [
        reservationRemoteDataSourceProvider.overrideWith(
          (ref) => server.actionsFor(_userId, _room),
        ),
        reservationStatusRemoteDataSourceProvider.overrideWith(
          (ref) => server.statusFor(_userId, _room),
        ),
      ],
    ),
  );
  await tester.tap(find.text('열기'));
  await tester.pumpAndSettle();
}

Future<int> _reserve(MockWasherServer server) async {
  final reservation = await server
      .actionsFor(_userId, _room)
      .createReservation(machineId: 1, startTime: '');
  return reservation.id;
}

CancelReservationResponse _response({
  bool penaltyApplied = true,
  String penaltyExpiresAt = '',
}) => CancelReservationResponse(
  success: true,
  message: '',
  penaltyApplied: penaltyApplied,
  penaltyExpiresAt: penaltyExpiresAt,
);

void main() {
  test('안내 수치는 서버 PenaltyConstants와 같다', () {
    expect(cancelCooldownMinutes, 5);
    expect(maxCancellationsInWindow, 4);
    expect(cancellationWindowHours, 48);
  });

  testWidgets('취소 확인 단계에서 같은 종류 기기 제한과 호실 제한 가능성을 안내한다', (tester) async {
    final server = MockWasherServer();
    await _openDialog(tester, server, await _reserve(server));

    expect(
      find.text('취소하면 같은 종류의 기기를 5분 동안 예약할 수 없어요.'),
      findsOneWidget,
    );
    expect(
      find.text(
        '48시간 안에 취소가 4번을 넘으면 우리 호실 전체의 예약이 48시간 동안 제한돼요. '
        '시간 초과로 자동 취소된 예약도 횟수에 포함돼요.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('뒤로가기로 닫으면 취소 요청을 보내지 않는다', (tester) async {
    final server = MockWasherServer();
    await _openDialog(tester, server, await _reserve(server));

    await tester.tap(find.text('뒤로가기'));
    await tester.pumpAndSettle();

    expect(find.byType(LaundryActionDialog), findsNothing);
    expect(server.calls(Endpoint.cancel), 0);
    expect(server.activeOf(_userId), isNotNull);
  });

  testWidgets('취소를 확정하면 패널티 만료 시각을 토스트로 안내한다', (tester) async {
    final server = MockWasherServer();
    await _openDialog(tester, server, await _reserve(server));

    await tester.tap(find.text('취소하기'));
    // pumpAndSettle은 토스트가 사라질 때까지 시간을 넘기므로 쓰지 않는다.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(server.calls(Endpoint.cancel), 1);
    expect(find.textContaining('까지 예약이 제한돼요.'), findsOneWidget);

    await tester.pump(const Duration(seconds: 6));
  });

  group('취소 성공 문구', () {
    test('패널티가 없으면 제한을 안내하지 않는다', () {
      expect(
        LaundryDialogActions.cancelSuccessMessage(
          _response(penaltyApplied: false),
        ),
        '예약이 취소되었어요.',
      );
    });

    test('만료 시각은 분 단위로 올림해 보여준다', () {
      expect(
        LaundryDialogActions.cancelSuccessMessage(
          _response(penaltyExpiresAt: '2999-01-01T21:30:01'),
        ),
        contains(
          '${_localHourMinute('2999-01-01T21:31:00+09:00')}까지 예약이 제한돼요.',
        ),
      );
      expect(
        LaundryDialogActions.cancelSuccessMessage(
          _response(penaltyExpiresAt: '2999-01-01T21:30:00'),
        ),
        contains(
          '${_localHourMinute('2999-01-01T21:30:00+09:00')}까지 예약이 제한돼요.',
        ),
      );
    });

    for (final (name, expiresAt) in [
      ('없으면(구버전 서버)', ''),
      ('이미 지났으면', '2000-01-01T00:00:00'),
      ('해석할 수 없으면', 'invalid'),
    ]) {
      test('만료 시각이 $name 시각 없이 안내한다', () {
        expect(
          LaundryDialogActions.cancelSuccessMessage(
            _response(penaltyExpiresAt: expiresAt),
          ),
          '예약이 취소되었어요.\n같은 종류의 기기는 잠시 예약이 제한돼요.',
        );
      });
    }
  });

  testWidgets('예약 시간이 만료돼도 취소 확인 다이얼로그를 띄우지 않는다', (tester) async {
    await tester.pumpWidget(
      _app(
        const MachineCardReservedByMeFooter(
          laundryMachineType: LaundryMachineType.washer,
          reservedAt: '2000-01-01T00:00:00',
          machineId: 1,
          reservationId: 100,
          machineName: 'Washer-4F-L1',
          showActions: true,
        ),
        overrides: [
          clockProvider.overrideWith((ref) => const Stream<DateTime>.empty()),
        ],
      ),
    );
    await tester.pump();

    expect(find.text('예약 만료까지: 만료됨'), findsOneWidget);
    expect(find.byType(LaundryActionDialog), findsNothing);
  });
}

/// 테스트를 실행하는 기기 시간대 기준 `HH:mm`.
String _localHourMinute(String iso) {
  final local = DateTime.parse(iso).toLocal();
  return '${local.hour.toString().padLeft(2, '0')}:'
      '${local.minute.toString().padLeft(2, '0')}';
}
