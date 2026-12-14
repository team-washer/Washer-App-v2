import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:washer/core/network/error.dart';
import 'package:washer/core/enums/machine_state.dart';
import 'package:washer/features/reservation/data/data_sources/remote/reservation_status_remote_data_source.dart';
import 'package:washer/features/reservation/data/models/local/active_reservation_model.dart';
import 'package:washer/features/reservation/data/models/local/machine_model.dart';
import 'package:washer/features/reservation/presentation/providers/reservation_status_provider.dart';
import 'package:washer/features/reservation/data/data_sources/remote/reservation_remote_data_source.dart';
import 'package:washer/features/reservation/data/models/remote/cancel_reservation_response.dart';
import 'package:washer/features/reservation/data/models/remote/reservation_availability_response.dart';
import 'package:washer/features/reservation/presentation/providers/reservation_action_provider.dart';
import 'package:washer/features/reservation/presentation/providers/reservation_exceptions.dart';
import 'package:washer/features/reservation/presentation/providers/reservation_sync_controller.dart';
import 'package:washer/features/user/data/models/my_user_model.dart';
import 'package:washer/features/user/presentation/providers/my_user_provider.dart';
import 'package:washer/shared/theme/washer_error_message.dart';

class FakeReservationRemoteDataSource implements ReservationRemoteDataSource {
  FakeReservationRemoteDataSource({
    this.createdReservation = _reservedReservation,
    this.createdReservationBuilder,
    this.cancelError,
    this.cancelFuture,
    this.cancelResponse = _noPenaltyCancel,
  });

  final ActiveReservationModel createdReservation;

  /// machineId 별로 다른 예약을 돌려줘야 하는 테스트용.
  final ActiveReservationModel Function(int machineId)?
  createdReservationBuilder;
  final Object? cancelError;
  final Future<CancelReservationResponse>? cancelFuture;
  final CancelReservationResponse cancelResponse;
  int? lastMachineId;
  String? lastStartTime;
  int? cancelledId;
  final List<int> createdMachineIds = [];
  final List<int> cancelledIds = [];

  @override
  Future<ActiveReservationModel> createReservation({
    required int machineId,
    required String startTime,
  }) async {
    lastMachineId = machineId;
    lastStartTime = startTime;
    createdMachineIds.add(machineId);
    return createdReservationBuilder?.call(machineId) ?? createdReservation;
  }

  @override
  Future<CancelReservationResponse> cancelReservation({required int id}) async {
    cancelledId = id;
    cancelledIds.add(id);
    final pendingCancel = cancelFuture;
    if (pendingCancel != null) {
      return pendingCancel;
    }
    final nextError = cancelError;
    if (nextError != null) {
      throw nextError;
    }
    return cancelResponse;
  }
}

const _noPenaltyCancel = CancelReservationResponse(
  success: true,
  message: '예약이 취소되었습니다.',
  penaltyApplied: false,
  penaltyExpiresAt: '',
);

const _reservedReservation = ActiveReservationModel(
  id: 114,
  userId: 15,
  userName: '이주언',
  userRoomNumber: '420',
  userStudentId: '3413',
  machineId: 83,
  machineName: 'Washer-4F-L1',
  reservedAt: '2026-04-09T15:28:44.436305512',
  expectedCompletionTime: null,
  status: 'RESERVED',
);

MachineStatusResponse _machineStatusResponse(int machineId) {
  return MachineStatusResponse(
    machines: [
      MachineModel(
        machineId: machineId,
        name: 'Washer-3F-L$machineId',
        type: 'WASHER',
        status: 'NORMAL',
        availability: 'AVAILABLE',
      ),
    ],
    totalCount: 1,
  );
}

class FakeReservationStatusRemoteDataSource
    implements ReservationStatusRemoteDataSource {
  FakeReservationStatusRemoteDataSource({
    required this.machineStatusLoader,
    this.activeReservationsLoader,
    this.myActiveReservationLoader,
    this.availabilityLoader,
  });

  final Future<MachineStatusResponse> Function() machineStatusLoader;
  final Future<List<ActiveReservationModel>> Function()?
  activeReservationsLoader;
  final Future<ActiveReservationModel?> Function()? myActiveReservationLoader;
  final Future<ReservationAvailabilityResponse> Function()? availabilityLoader;

  @override
  Future<List<ActiveReservationModel>> getActiveReservations() {
    return activeReservationsLoader?.call() ?? Future.value(const []);
  }

  @override
  Future<ActiveReservationModel?> getMyActiveReservation() {
    return myActiveReservationLoader?.call() ?? Future.value(null);
  }

  @override
  Future<ReservationAvailabilityResponse> getReservationAvailability() {
    return availabilityLoader?.call() ??
        Future.value(const ReservationAvailabilityResponse());
  }

  @override
  Future<MachineStatusResponse> getMachineStatus() {
    return machineStatusLoader();
  }
}

class _CancelTestUserNotifier extends MyUserNotifier {
  @override
  Future<MyUserModel?> build() async =>
      const MyUserModel(id: 15, name: '나', roomNumber: '420');
}

void main() {
  group('#326 취소 성공 경계', () {
    final roommate = _reservedReservation.copyWith(id: 200, userId: 16);
    late List<ActiveReservationModel> room;
    late Object? roomError;
    late Object? machineError;
    late Completer<ActiveReservationModel?> pollingResponse;
    late Completer<CancelReservationResponse> deleteResponse;
    late ProviderContainer container;
    late ReservationSyncController controller;

    setUp(() async {
      room = [_reservedReservation, roommate];
      roomError = null;
      machineError = null;
      pollingResponse = Completer<ActiveReservationModel?>();
      deleteResponse = Completer<CancelReservationResponse>();
      container = ProviderContainer(
        overrides: [
          myUserProvider.overrideWith(_CancelTestUserNotifier.new),
          reservationRemoteDataSourceProvider.overrideWith(
            (ref) => FakeReservationRemoteDataSource(
              cancelFuture: deleteResponse.future,
            ),
          ),
          reservationStatusRemoteDataSourceProvider.overrideWith(
            (ref) => FakeReservationStatusRemoteDataSource(
              machineStatusLoader: () async {
                if (machineError != null) throw machineError!;
                return const MachineStatusResponse(machines: [], totalCount: 0);
              },
              activeReservationsLoader: () async {
                if (roomError != null) throw roomError!;
                return room;
              },
              myActiveReservationLoader: () => pollingResponse.future,
            ),
          ),
        ],
      );
      addTearDown(container.dispose);
      await Future.wait([
        container.read(myUserProvider.future),
        container.read(activeReservationProvider.future),
        container.read(machineStatusProvider.future),
        container.read(reservationActionProvider.future),
      ]);
      controller = container.read(reservationSyncControllerProvider);
      expect(controller.isPolling, isTrue);
    });

    test('취소 성공 뒤 호실 조회가 실패해도 이전 polling이 예약을 되살리지 않는다', () async {
      final polling = controller.syncActiveReservation();
      roomError = Exception('취소 후 호실 조회 실패');
      final cancellation = container
          .read(reservationActionProvider.notifier)
          .cancel(reservationId: 114);
      deleteResponse.complete(_noPenaltyCancel);

      expect(await cancellation, isNotNull);
      expect(
        container.read(reservationActionProvider),
        isA<AsyncData<ActiveReservationModel?>>(),
      );
      final afterCancellation = container.read(activeReservationProvider).value;
      pollingResponse.complete(_reservedReservation);
      await polling;

      expect(afterCancellation, [roommate]);
      expect(container.read(activeReservationProvider).value, [roommate]);
      expect(controller.isPolling, isFalse);
      expect(controller.restorePollingFromCurrentState(), isFalse);
    });

    test('DELETE 실패 시 예약을 유지하고 polling 복원 보류를 해제한다', () async {
      final cancellation = container
          .read(reservationActionProvider.notifier)
          .cancel(reservationId: 114);
      expect(controller.isPolling, isFalse);
      deleteResponse.completeError(Exception('DELETE 실패'));

      expect(await cancellation, isNull);
      expect(container.read(reservationActionProvider).hasError, isTrue);
      expect(container.read(activeReservationProvider).value, room);
      expect(controller.isPolling, isTrue);
      controller.stopPolling();
      expect(controller.restorePollingFromCurrentState(), isTrue);
    });

    test('정상 취소는 내 예약만 제거하고 polling을 중단한다', () async {
      final polling = controller.syncActiveReservation();
      final cancellation = container
          .read(reservationActionProvider.notifier)
          .cancel(reservationId: 114);
      room = [roommate];
      deleteResponse.complete(_noPenaltyCancel);

      expect(await cancellation, isNotNull);
      pollingResponse.complete(_reservedReservation);
      await polling;
      expect(container.read(activeReservationProvider).value, [roommate]);
      expect(controller.isPolling, isFalse);
    });

    test('취소 뒤 기기 조회 실패도 취소 실패로 처리하지 않는다', () async {
      final cancellation = container
          .read(reservationActionProvider.notifier)
          .cancel(reservationId: 114);
      room = [roommate];
      machineError = Exception('취소 후 기기 조회 실패');
      deleteResponse.complete(_noPenaltyCancel);

      expect(await cancellation, isNotNull);
      expect(container.read(reservationActionProvider).hasError, isFalse);
      expect(container.read(activeReservationProvider).value, [roommate]);
      expect(container.read(machineStatusProvider).hasError, isTrue);
      expect(controller.isPolling, isFalse);
    });
  });

  group('MachineModel placement', () {
    test('parses floor side and number from machine name', () {
      const model = MachineModel(
        machineId: 1,
        name: 'Washer-3F-L1',
        type: 'WASHER',
        status: 'NORMAL',
        availability: 'AVAILABLE',
      );

      expect(model.placement, isNotNull);
      expect(model.placement!.floor, '3F');
      expect(model.placement!.side, MachineSide.left);
      expect(model.placement!.number, 1);
      expect(model.floorNumber, 3);
    });

    test('returns null placement for unexpected name', () {
      const model = MachineModel(
        machineId: 1,
        name: 'Laundry Room A',
        type: 'WASHER',
        status: 'NORMAL',
        availability: 'AVAILABLE',
      );

      expect(model.placement, isNull);
      expect(model.floorNumber, isNull);
    });
  });

  group('MachineModel state helpers', () {
    test('treats reserved machine as unavailable for use', () {
      const model = MachineModel(
        machineId: 1,
        name: 'Washer-3F-L1',
        type: 'WASHER',
        status: 'NORMAL',
        availability: 'RESERVED',
        reservationId: 100,
      );

      expect(model.hasReservation, isTrue);
      expect(model.isAvailable, isFalse);
      expect(model.isReserved, isTrue);
      expect(model.isInUse, isFalse);
    });

    test('treats running machine as in use', () {
      const model = MachineModel(
        machineId: 1,
        name: 'Dryer-4F-R2',
        type: 'DRYER',
        status: 'NORMAL',
        availability: 'UNAVAILABLE',
        operatingState: 'RUN',
      );

      expect(model.machineState, MachineState.run);
      expect(model.isUnavailable, isFalse);
      expect(model.isAvailable, isFalse);
      expect(model.isInUse, isTrue);
    });

    test(
      'server UNAVAILABLE stays in use even if SmartThings reports finished',
      () {
        // #228: 운전중 판정은 서버 availability가 기준. operatingState는 판정에 쓰지 않는다.
        const model = MachineModel(
          machineId: 1,
          name: 'Dryer-4F-R2',
          type: 'DRYER',
          status: 'NORMAL',
          availability: 'UNAVAILABLE',
          operatingState: 'FINISHED',
        );

        expect(model.isInUse, isTrue);
        expect(model.isAvailable, isFalse);
      },
    );

    test(
      'server AVAILABLE is reservable even if SmartThings reports running',
      () {
        // #228: availability가 AVAILABLE이면 예약 가능. operatingState는 무시한다.
        const model = MachineModel(
          machineId: 1,
          name: 'Washer-3F-L1',
          type: 'WASHER',
          status: 'NORMAL',
          availability: 'AVAILABLE',
          operatingState: 'RUN',
        );

        expect(model.isInUse, isFalse);
        expect(model.isReserved, isFalse);
        expect(model.isAvailable, isTrue);
      },
    );

    test(
      'treats unavailable status as not in use even without operating state',
      () {
        const model = MachineModel(
          machineId: 1,
          name: 'Dryer-4F-R2',
          type: 'DRYER',
          status: 'ERROR',
          availability: 'UNAVAILABLE',
        );

        expect(model.isUnavailable, isTrue);
        expect(model.isInUse, isFalse);
      },
    );
  });

  group('machineStatusProvider', () {
    test('loads machine status successfully', () async {
      final response = MachineStatusResponse(
        machines: const [
          MachineModel(
            machineId: 1,
            name: 'Washer-3F-L1',
            type: 'WASHER',
            status: 'NORMAL',
            availability: 'AVAILABLE',
          ),
        ],
        totalCount: 1,
      );

      final container = ProviderContainer(
        overrides: [
          reservationStatusRemoteDataSourceProvider.overrideWith(
            (ref) => FakeReservationStatusRemoteDataSource(
              machineStatusLoader: () async => response,
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      final result = await container.read(machineStatusProvider.future);

      expect(result, response);
      expect(container.read(pollingErrorProvider), isNull);
    });

    test('stores polling error message when server is unavailable', () async {
      final error = DioException(
        requestOptions: RequestOptions(path: '/machines'),
        type: DioExceptionType.connectionError,
        error: const SocketException('Connection refused'),
      );

      final container = ProviderContainer(
        overrides: [
          reservationStatusRemoteDataSourceProvider.overrideWith(
            (ref) => FakeReservationStatusRemoteDataSource(
              machineStatusLoader: () =>
                  Future<MachineStatusResponse>.error(error),
            ),
          ),
        ],
      );
      addTearDown(container.dispose);
      final errorState = Completer<AsyncValue<MachineStatusResponse>>();
      final subscription = container.listen<AsyncValue<MachineStatusResponse>>(
        machineStatusProvider,
        (_, next) {
          if (next.hasError && !errorState.isCompleted) {
            errorState.complete(next);
          }
        },
        fireImmediately: true,
      );
      addTearDown(subscription.close);

      final state = await errorState.future.timeout(const Duration(seconds: 5));

      expect(state.error, isA<DioException>());
      expect(
        container.read(pollingErrorProvider)?.message,
        '네트워크 연결을 확인해주세요.',
      );
    });

    test('refresh replaces state with latest machine status', () async {
      var callCount = 0;
      final firstResponse = MachineStatusResponse(
        machines: const [
          MachineModel(
            machineId: 1,
            name: 'Washer-3F-L1',
            type: 'WASHER',
            status: 'NORMAL',
            availability: 'AVAILABLE',
          ),
        ],
        totalCount: 1,
      );
      final secondResponse = MachineStatusResponse(
        machines: const [
          MachineModel(
            machineId: 2,
            name: 'Dryer-3F-R1',
            type: 'DRYER',
            status: 'NORMAL',
            availability: 'UNAVAILABLE',
          ),
        ],
        totalCount: 1,
      );

      final container = ProviderContainer(
        overrides: [
          reservationStatusRemoteDataSourceProvider.overrideWith(
            (ref) => FakeReservationStatusRemoteDataSource(
              machineStatusLoader: () async {
                callCount += 1;
                return callCount == 1 ? firstResponse : secondResponse;
              },
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      await container.read(machineStatusProvider.future);
      await container.read(machineStatusProvider.notifier).refresh();

      expect(container.read(machineStatusProvider).value, secondResponse);
    });

    test('늦게 도착한 오래된 refresh 성공 응답은 최신 성공 상태를 덮지 않는다', () async {
      final firstRefresh = Completer<MachineStatusResponse>();
      final secondRefresh = Completer<MachineStatusResponse>();
      final initial = _machineStatusResponse(1);
      final stale = _machineStatusResponse(2);
      final latest = _machineStatusResponse(3);
      var callCount = 0;
      final container = ProviderContainer(
        overrides: [
          reservationStatusRemoteDataSourceProvider.overrideWith(
            (ref) => FakeReservationStatusRemoteDataSource(
              machineStatusLoader: () {
                callCount += 1;
                return switch (callCount) {
                  1 => Future.value(initial),
                  2 => firstRefresh.future,
                  3 => secondRefresh.future,
                  _ => throw StateError('예상하지 못한 기기 상태 요청입니다.'),
                };
              },
            ),
          ),
        ],
      );
      addTearDown(container.dispose);
      await container.read(machineStatusProvider.future);

      final notifier = container.read(machineStatusProvider.notifier);
      final staleRequest = notifier.refresh();
      final latestRequest = notifier.refresh();
      secondRefresh.complete(latest);
      await latestRequest;
      firstRefresh.complete(stale);
      await staleRequest;

      expect(container.read(machineStatusProvider).value, latest);
    });

    test('늦게 도착한 오래된 refresh 실패는 최신 성공 상태를 바꾸지 않는다', () async {
      final firstRefresh = Completer<MachineStatusResponse>();
      final secondRefresh = Completer<MachineStatusResponse>();
      final initial = _machineStatusResponse(1);
      final latest = _machineStatusResponse(3);
      final staleError = DioException(
        requestOptions: RequestOptions(path: '/machines'),
        type: DioExceptionType.connectionError,
      );
      var callCount = 0;
      final container = ProviderContainer(
        overrides: [
          reservationStatusRemoteDataSourceProvider.overrideWith(
            (ref) => FakeReservationStatusRemoteDataSource(
              machineStatusLoader: () {
                callCount += 1;
                return switch (callCount) {
                  1 => Future.value(initial),
                  2 => firstRefresh.future,
                  3 => secondRefresh.future,
                  _ => throw StateError('예상하지 못한 기기 상태 요청입니다.'),
                };
              },
            ),
          ),
        ],
      );
      addTearDown(container.dispose);
      await container.read(machineStatusProvider.future);

      final notifier = container.read(machineStatusProvider.notifier);
      final staleRequest = notifier.refresh();
      final latestRequest = notifier.refresh();
      secondRefresh.complete(latest);
      await latestRequest;
      firstRefresh.completeError(staleError);
      await staleRequest;

      final state = container.read(machineStatusProvider);
      expect(state.hasError, isFalse);
      expect(state.value, latest);
      expect(container.read(pollingErrorProvider), isNull);
    });

    test('가장 최신 refresh가 실패하면 기존처럼 오류 상태를 표시한다', () async {
      final refreshCompleter = Completer<MachineStatusResponse>();
      final error = DioException(
        requestOptions: RequestOptions(path: '/machines'),
        type: DioExceptionType.connectionError,
      );
      var callCount = 0;
      final container = ProviderContainer(
        overrides: [
          reservationStatusRemoteDataSourceProvider.overrideWith(
            (ref) => FakeReservationStatusRemoteDataSource(
              machineStatusLoader: () {
                callCount += 1;
                return callCount == 1
                    ? Future.value(_machineStatusResponse(1))
                    : refreshCompleter.future;
              },
            ),
          ),
        ],
      );
      addTearDown(container.dispose);
      await container.read(machineStatusProvider.future);

      final refresh = container.read(machineStatusProvider.notifier).refresh();
      refreshCompleter.completeError(error);
      await refresh;

      final state = container.read(machineStatusProvider);
      expect(state.hasError, isTrue);
      expect(state.error, same(error));
      expect(
        container.read(pollingErrorProvider)?.message,
        '네트워크 연결을 확인해주세요.',
      );
    });

    test('build보다 늦게 시작한 refresh 결과를 오래된 build 응답이 덮지 않는다', () async {
      final buildCompleter = Completer<MachineStatusResponse>();
      final refreshCompleter = Completer<MachineStatusResponse>();
      final stale = _machineStatusResponse(1);
      final latest = _machineStatusResponse(2);
      var callCount = 0;
      final container = ProviderContainer(
        overrides: [
          reservationStatusRemoteDataSourceProvider.overrideWith(
            (ref) => FakeReservationStatusRemoteDataSource(
              machineStatusLoader: () {
                callCount += 1;
                return callCount == 1
                    ? buildCompleter.future
                    : refreshCompleter.future;
              },
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      final build = container.read(machineStatusProvider.future);
      final refresh = container.read(machineStatusProvider.notifier).refresh();
      refreshCompleter.complete(latest);
      await refresh;
      buildCompleter.complete(stale);

      expect(await build, latest);
      expect(container.read(machineStatusProvider).value, latest);
    });

    test('build와 겹친 최신 refresh 실패를 오래된 build 성공이 덮지 않는다', () async {
      final buildCompleter = Completer<MachineStatusResponse>();
      final refreshCompleter = Completer<MachineStatusResponse>();
      final error = DioException(
        requestOptions: RequestOptions(path: '/machines'),
        type: DioExceptionType.connectionError,
      );
      var callCount = 0;
      final container = ProviderContainer(
        overrides: [
          reservationStatusRemoteDataSourceProvider.overrideWith(
            (ref) => FakeReservationStatusRemoteDataSource(
              machineStatusLoader: () {
                callCount += 1;
                return callCount == 1
                    ? buildCompleter.future
                    : refreshCompleter.future;
              },
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      final build = container.read(machineStatusProvider.future);
      final refresh = container.read(machineStatusProvider.notifier).refresh();
      refreshCompleter.completeError(error);
      await refresh;
      buildCompleter.complete(_machineStatusResponse(1));

      await expectLater(build, throwsA(same(error)));
      final state = container.read(machineStatusProvider);
      expect(state.hasError, isTrue);
      expect(state.error, same(error));
    });
  });

  group('ReservationActionNotifier', () {
    test('예약 성공 시 생성된 예약을 상태에 담고 상태 데이터를 갱신한다', () async {
      final reservationDataSource = FakeReservationRemoteDataSource();
      final container = ProviderContainer(
        overrides: [
          reservationRemoteDataSourceProvider.overrideWith(
            (ref) => reservationDataSource,
          ),
          reservationStatusRemoteDataSourceProvider.overrideWith(
            (ref) => FakeReservationStatusRemoteDataSource(
              machineStatusLoader: () async =>
                  const MachineStatusResponse(machines: [], totalCount: 0),
              activeReservationsLoader: () async => const [
                _reservedReservation,
              ],
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      final result = await container
          .read(reservationActionProvider.notifier)
          .reserve(machineId: 83);

      expect(reservationDataSource.lastMachineId, 83);
      expect(reservationDataSource.lastStartTime, isNotNull);
      expect(result, _reservedReservation);
      expect(container.read(activeReservationProvider).value, const [
        _reservedReservation,
      ]);
    });

    group('#393: 진행 중 요청 차단', () {
      /// 진행 중인 요청 종류가 [running]인 거절 예외를 던지는지.
      Matcher throwsInProgress(ReservationAction running) => throwsA(
        isA<ReservationActionInProgressException>().having(
          (e) => e.runningAction,
          'runningAction',
          running,
        ),
      );

      late FakeReservationRemoteDataSource reservationDataSource;
      late ProviderContainer container;
      late ReservationActionNotifier notifier;

      void setUpNotifier({
        Object? cancelError,
        Future<CancelReservationResponse>? cancelFuture,
      }) {
        reservationDataSource = FakeReservationRemoteDataSource(
          createdReservationBuilder: (machineId) =>
              _reservedReservation.copyWith(machineId: machineId),
          cancelError: cancelError,
          cancelFuture: cancelFuture,
        );
        container = ProviderContainer(
          overrides: [
            reservationRemoteDataSourceProvider.overrideWith(
              (ref) => reservationDataSource,
            ),
            reservationStatusRemoteDataSourceProvider.overrideWith(
              (ref) => FakeReservationStatusRemoteDataSource(
                machineStatusLoader: () async =>
                    const MachineStatusResponse(machines: [], totalCount: 0),
              ),
            ),
          ],
        );
        addTearDown(container.dispose);
        notifier = container.read(reservationActionProvider.notifier);
      }

      setUp(setUpNotifier);

      test('같은 기기를 연달아 누르면 요청은 한 번만 나가고 두 번째는 거절된다', () async {
        final first = notifier.reserve(machineId: 83);
        final second = notifier.reserve(machineId: 83);

        await expectLater(
          second,
          throwsInProgress(ReservationAction.reserve),
        );
        expect((await first)?.machineId, 83);
        expect(reservationDataSource.createdMachineIds, [83]);
      });

      test('#261: 다른 기기를 누르면 진행 중인 결과에 합류하지 않고 거절된다', () async {
        // 83 이 아직 진행 중인 상태에서 84 를 누른다.
        final first = notifier.reserve(machineId: 83);
        final second = notifier.reserve(machineId: 84);

        // 합류하면 84 호출이 83 의 결과를 그대로 받아 성공으로 처리된다.
        await expectLater(
          second,
          throwsInProgress(ReservationAction.reserve),
        );
        expect((await first)?.machineId, 83);
        expect(reservationDataSource.createdMachineIds, [83]);
      });

      test('취소가 진행 중이면 다른 취소·예약도 거절된다', () async {
        final first = notifier.cancel(reservationId: 114);

        await expectLater(
          notifier.cancel(reservationId: 115),
          throwsInProgress(ReservationAction.cancel),
        );
        await expectLater(
          notifier.reserve(machineId: 83),
          throwsInProgress(ReservationAction.cancel),
        );
        expect(await first, isNotNull);
        expect(reservationDataSource.cancelledIds, [114]);
        expect(reservationDataSource.createdMachineIds, isEmpty);
      });

      test('거절된 요청은 진행 중인 요청의 상태를 바꾸지 않는다', () async {
        final cancelCompleter = Completer<CancelReservationResponse>();
        setUpNotifier(cancelFuture: cancelCompleter.future);
        // 화면이 provider를 구독한 뒤처럼 build()가 끝난 상태에서 시작한다.
        await container.read(reservationActionProvider.future);

        final first = notifier.cancel(reservationId: 114);
        expect(container.read(reservationActionProvider).isLoading, isTrue);

        await expectLater(
          notifier.reserve(machineId: 83),
          throwsInProgress(ReservationAction.cancel),
        );
        expect(container.read(reservationActionProvider).isLoading, isTrue);

        cancelCompleter.complete(_noPenaltyCancel);
        expect(await first, isNotNull);
        expect(container.read(reservationActionProvider).hasError, isFalse);
        expect(reservationDataSource.createdMachineIds, isEmpty);
      });

      test('요청이 성공으로 끝나면 다음 요청을 보낼 수 있다', () async {
        await notifier.reserve(machineId: 83);
        await notifier.cancel(reservationId: 114);
        await notifier.reserve(machineId: 84);

        expect(reservationDataSource.createdMachineIds, [83, 84]);
        expect(reservationDataSource.cancelledIds, [114]);
      });

      test('요청이 실패로 끝나도 다음 요청을 보낼 수 있다', () async {
        setUpNotifier(cancelError: Exception('cancel failed'));

        expect(await notifier.reserve(machineId: 83), isNotNull);
        expect(await notifier.cancel(reservationId: 114), isNull);
        expect((await notifier.reserve(machineId: 84))?.machineId, 84);
        expect(reservationDataSource.createdMachineIds, [83, 84]);
      });

      test('진행 중 거절 예외는 진행 중인 요청 종류를 사용자 문구로 알려준다', () {
        expect(
          AppException.from(
            const ReservationActionInProgressException(
              ReservationAction.reserve,
            ),
          ).message,
          WasherErrorMessage.reservationInProgress,
        );
        expect(
          AppException.from(
            const ReservationActionInProgressException(
              ReservationAction.cancel,
            ),
          ).message,
          WasherErrorMessage.reservationCancelInProgress,
        );
      });
    });

    test('#323: 취소 요청 중 목록이 갱신돼도 polling을 다시 시작하지 않는다', () async {
      final cancelCompleter = Completer<CancelReservationResponse>();
      final reservationDataSource = FakeReservationRemoteDataSource(
        cancelFuture: cancelCompleter.future,
      );
      final container = ProviderContainer(
        overrides: [
          reservationRemoteDataSourceProvider.overrideWith(
            (ref) => reservationDataSource,
          ),
          reservationStatusRemoteDataSourceProvider.overrideWith(
            (ref) => FakeReservationStatusRemoteDataSource(
              machineStatusLoader: () async =>
                  const MachineStatusResponse(machines: [], totalCount: 0),
              activeReservationsLoader: () async => const [
                _reservedReservation,
              ],
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      await container.read(activeReservationProvider.future);
      final controller = container.read(reservationSyncControllerProvider)
        ..startPolling(reservationId: 114, userId: 15);
      addTearDown(controller.stopPolling);

      final cancellation = container
          .read(reservationActionProvider.notifier)
          .cancel(reservationId: 114);
      expect(controller.isPolling, isFalse);

      await container.read(activeReservationProvider.notifier).refresh();
      expect(
        controller.isPolling,
        isFalse,
        reason: '취소 중에는 기존 예약 재조회가 polling을 복구하면 안 된다',
      );

      cancelCompleter.complete(_noPenaltyCancel);
      expect(await cancellation, isNotNull);
      expect(controller.isPolling, isFalse);
    });

    test('예약 전 조회 결과 이미 예약된 기기면 요청을 보내지 않고 예외를 담는다', () async {
      final reservationDataSource = FakeReservationRemoteDataSource();
      final container = ProviderContainer(
        overrides: [
          reservationRemoteDataSourceProvider.overrideWith(
            (ref) => reservationDataSource,
          ),
          reservationStatusRemoteDataSourceProvider.overrideWith(
            (ref) => FakeReservationStatusRemoteDataSource(
              machineStatusLoader: () async => const MachineStatusResponse(
                machines: [
                  MachineModel(
                    machineId: 83,
                    name: 'Washer-4F-L1',
                    type: 'WASHER',
                    status: 'NORMAL',
                    availability: 'RESERVED',
                    reservationId: 114,
                  ),
                ],
                totalCount: 1,
              ),
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      final result = await container
          .read(reservationActionProvider.notifier)
          .reserve(machineId: 83);

      expect(result, isNull);
      expect(reservationDataSource.lastMachineId, isNull);
      expect(
        container.read(reservationActionProvider).error,
        isA<AlreadyReservedException>(),
      );
    });

    test(
      '#267: previous reservation failure is not rethrown on retry',
      () async {
        final reservationDataSource = FakeReservationRemoteDataSource();
        final container = ProviderContainer(
          overrides: [
            reservationRemoteDataSourceProvider.overrideWith(
              (ref) => reservationDataSource,
            ),
            reservationStatusRemoteDataSourceProvider.overrideWith(
              (ref) => FakeReservationStatusRemoteDataSource(
                machineStatusLoader: () async => const MachineStatusResponse(
                  machines: [
                    MachineModel(
                      machineId: 83,
                      name: 'Washer-4F-L1',
                      type: 'WASHER',
                      status: 'NORMAL',
                      availability: 'RESERVED',
                      reservationId: 114,
                    ),
                  ],
                  totalCount: 1,
                ),
              ),
            ),
          ],
        );
        addTearDown(container.dispose);

        final firstResult = await container
            .read(reservationActionProvider.notifier)
            .reserve(machineId: 83);

        expect(firstResult, isNull);
        expect(
          container.read(reservationActionProvider).error,
          isA<AlreadyReservedException>(),
        );

        await expectLater(
          container
              .read(reservationActionProvider.notifier)
              .reserve(machineId: 83),
          completion(isNull),
        );
      },
    );

    test('#267: AlreadyReservedException is mapped to user message', () {
      expect(
        AppException.from(const AlreadyReservedException()).message,
        '이미 예약된 기기입니다.',
      );
    });

    test('#256: 첫 조회에서만 사용중으로 보이면 재확인 후 예약을 진행한다', () async {
      var callCount = 0;
      const reservedResponse = MachineStatusResponse(
        machines: [
          MachineModel(
            machineId: 83,
            name: 'Washer-4F-L1',
            type: 'WASHER',
            status: 'NORMAL',
            availability: 'RESERVED',
            reservationId: 114,
          ),
        ],
        totalCount: 1,
      );
      const availableResponse = MachineStatusResponse(
        machines: [
          MachineModel(
            machineId: 83,
            name: 'Washer-4F-L1',
            type: 'WASHER',
            status: 'NORMAL',
            availability: 'AVAILABLE',
          ),
        ],
        totalCount: 1,
      );
      final reservationDataSource = FakeReservationRemoteDataSource();
      final container = ProviderContainer(
        overrides: [
          reservationRemoteDataSourceProvider.overrideWith(
            (ref) => reservationDataSource,
          ),
          reservationStatusRemoteDataSourceProvider.overrideWith(
            (ref) => FakeReservationStatusRemoteDataSource(
              // 첫 조회는 사용중, 그 이후로는 계속 사용 가능으로 응답한다.
              // (재확인 이후 refreshReservationStatusProviders가 추가로 상태를 조회한다)
              machineStatusLoader: () async {
                callCount += 1;
                return callCount == 1 ? reservedResponse : availableResponse;
              },
              activeReservationsLoader: () async => const [
                _reservedReservation,
              ],
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      final result = await container
          .read(reservationActionProvider.notifier)
          .reserve(machineId: 83);

      expect(callCount, greaterThanOrEqualTo(2));
      expect(reservationDataSource.lastMachineId, 83);
      expect(result, _reservedReservation);
    });

    test('예약 취소 실패 시 서버 메시지를 상태에 담는다', () async {
      final error = DioException(
        requestOptions: RequestOptions(path: '/reservations/114'),
        response: Response<dynamic>(
          requestOptions: RequestOptions(path: '/reservations/114'),
          data: {'message': '예약 취소 시간이 지났습니다.'},
        ),
      );
      final reservationDataSource = FakeReservationRemoteDataSource(
        cancelError: error,
      );
      final container = ProviderContainer(
        overrides: [
          reservationRemoteDataSourceProvider.overrideWith(
            (ref) => reservationDataSource,
          ),
          reservationStatusRemoteDataSourceProvider.overrideWith(
            (ref) => FakeReservationStatusRemoteDataSource(
              machineStatusLoader: () async =>
                  const MachineStatusResponse(machines: [], totalCount: 0),
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      final result = await container
          .read(reservationActionProvider.notifier)
          .cancel(reservationId: 114);

      expect(reservationDataSource.cancelledId, 114);
      expect(result, isNull);
      expect(
        AppException.from(
          container.read(reservationActionProvider).error,
        ).message,
        '예약 취소 시간이 지났습니다.',
      );
    });

    // 패널티는 앱이 기록하지 않고 서버(reservations/availability) 상태를 따른다.
    ProviderContainer penaltyContainer({
      required FakeReservationRemoteDataSource reservationDataSource,
      required Future<ReservationAvailabilityResponse> Function()
      availabilityLoader,
    }) {
      final container = ProviderContainer(
        overrides: [
          reservationRemoteDataSourceProvider.overrideWith(
            (ref) => reservationDataSource,
          ),
          reservationStatusRemoteDataSourceProvider.overrideWith(
            (ref) => FakeReservationStatusRemoteDataSource(
              machineStatusLoader: () async =>
                  const MachineStatusResponse(machines: [], totalCount: 0),
              availabilityLoader: availabilityLoader,
            ),
          ),
        ],
      );
      addTearDown(container.dispose);
      return container;
    }

    test(
      '서버가 패널티 중(canReserve=false, 만료 전)이라고 하면 요청을 보내지 않고 예외를 담는다',
      () async {
        final reservationDataSource = FakeReservationRemoteDataSource();
        // 오프셋 없는 문자열은 앱이 KST로 해석하므로, 실행 환경의 시간대(CI=UTC 등)와
        // 무관하게 미래가 되도록 절대 시각(Z)으로 만든다.
        final expiry = DateTime.now().toUtc().add(const Duration(minutes: 5));
        final container = penaltyContainer(
          reservationDataSource: reservationDataSource,
          availabilityLoader: () async => ReservationAvailabilityResponse(
            canReserve: false,
            penaltyExpiresAt: expiry.toIso8601String(),
          ),
        );

        final result = await container
            .read(reservationActionProvider.notifier)
            .reserve(machineId: 83);

        expect(result, isNull);
        // 예약(POST) 요청이 나가지 않아야 한다.
        expect(reservationDataSource.lastMachineId, isNull);
        expect(
          container.read(reservationActionProvider).error,
          isA<ReservationPenaltyException>(),
        );
      },
    );

    test('취소로 패널티가 부과돼도 앱이 기록하지 않고 다음 예약 시 서버 상태로 판단한다', () async {
      final reservationDataSource = FakeReservationRemoteDataSource(
        cancelResponse: const CancelReservationResponse(
          success: true,
          message: '취소되었으나 패널티가 부과되었습니다.',
          penaltyApplied: true,
          penaltyExpiresAt: '2999-01-01T00:00:00',
        ),
      );
      var penalized = false;
      final container = penaltyContainer(
        reservationDataSource: reservationDataSource,
        availabilityLoader: () async => penalized
            ? const ReservationAvailabilityResponse(
                canReserve: false,
                penaltyExpiresAt: '2999-01-01T00:00:00',
              )
            : const ReservationAvailabilityResponse(),
      );

      final cancelled = await container
          .read(reservationActionProvider.notifier)
          .cancel(reservationId: 114);
      expect(cancelled?.penaltyApplied, isTrue);

      // 서버가 패널티를 반영한 뒤의 첫 예약 시도만 막힌다.
      penalized = true;
      final result = await container
          .read(reservationActionProvider.notifier)
          .reserve(machineId: 83);

      expect(result, isNull);
      expect(
        container.read(reservationActionProvider).error,
        isA<ReservationPenaltyException>(),
      );
    });

    test('예약 불가이지만 패널티 만료 시각이 없으면(호실 금지 등) 막지 않고 서버에 맡긴다', () async {
      final reservationDataSource = FakeReservationRemoteDataSource();
      final container = penaltyContainer(
        reservationDataSource: reservationDataSource,
        availabilityLoader: () async => const ReservationAvailabilityResponse(
          canReserve: false,
          isBanned: true,
        ),
      );

      await container
          .read(reservationActionProvider.notifier)
          .reserve(machineId: 83);

      expect(reservationDataSource.lastMachineId, 83);
    });

    test('패널티 만료 시각이 이미 지났으면 예약을 진행한다', () async {
      final reservationDataSource = FakeReservationRemoteDataSource();
      final container = penaltyContainer(
        reservationDataSource: reservationDataSource,
        availabilityLoader: () async => const ReservationAvailabilityResponse(
          canReserve: false,
          penaltyExpiresAt: '2000-01-01T00:00:00',
        ),
      );

      await container
          .read(reservationActionProvider.notifier)
          .reserve(machineId: 83);

      expect(reservationDataSource.lastMachineId, 83);
    });

    test('예약 가능 상태 조회가 실패해도 예약 요청은 진행한다(서버가 최종 검증)', () async {
      final reservationDataSource = FakeReservationRemoteDataSource();
      final container = penaltyContainer(
        reservationDataSource: reservationDataSource,
        availabilityLoader: () async => throw Exception('네트워크 오류'),
      );

      final result = await container
          .read(reservationActionProvider.notifier)
          .reserve(machineId: 83);

      expect(reservationDataSource.lastMachineId, 83);
      expect(result, _reservedReservation);
    });
  });

  group('ReservationSyncController', () {
    const runningReservation = ActiveReservationModel(
      id: 114,
      userId: 15,
      userName: '이주언',
      userRoomNumber: '420',
      userStudentId: '3413',
      machineId: 83,
      machineName: 'Washer-4F-L1',
      reservedAt: '2026-04-09T15:28:44.436305512',
      expectedCompletionTime: '2026-04-09T16:28:44.436305512',
      status: 'RUNNING',
    );

    // #276: RUNNING + expectedCompletionTime이 있어도, 서버가 여전히 활성
    // 예약으로 응답하는 한 완료 확정 전까지 polling을 멈추면 안 된다.
    test('서버가 활성 예약을 계속 반환하면 완료 예정 시각이 있어도 polling을 유지한다', () async {
      final container = ProviderContainer(
        overrides: [
          reservationStatusRemoteDataSourceProvider.overrideWith(
            (ref) => FakeReservationStatusRemoteDataSource(
              machineStatusLoader: () async =>
                  const MachineStatusResponse(machines: [], totalCount: 0),
              myActiveReservationLoader: () async => runningReservation,
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      // 호실 목록의 첫 조회(build)를 먼저 소비시켜, polling 결과가 덮이지 않게 한다.
      await container.read(activeReservationProvider.future);

      final controller = container.read(reservationSyncControllerProvider);
      controller.startPolling();
      addTearDown(controller.stopPolling);

      await controller.syncActiveReservation();

      expect(controller.isPolling, isTrue);
      expect(container.read(activeReservationProvider).value, const [
        runningReservation,
      ]);
    });

    test('서버가 내 활성 예약을 null로 응답하면 polling을 멈추고 홈 예약을 제거한다', () async {
      var pollCount = 0;
      var roomCount = 0;
      final container = ProviderContainer(
        overrides: [
          reservationStatusRemoteDataSourceProvider.overrideWith(
            (ref) => FakeReservationStatusRemoteDataSource(
              machineStatusLoader: () async =>
                  const MachineStatusResponse(machines: [], totalCount: 0),
              // 첫 호출은 홈 최초 진입. 이후(종료 시 동기화)에는 끝난 예약이 서버 목록에서도 빠진다.
              activeReservationsLoader: () async {
                roomCount += 1;
                return roomCount == 1 ? const [runningReservation] : const [];
              },
              myActiveReservationLoader: () async {
                pollCount += 1;
                return pollCount <= 1 ? runningReservation : null;
              },
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      await container.read(activeReservationProvider.future);

      final controller = container.read(reservationSyncControllerProvider);
      controller.startPolling(reservationId: runningReservation.id);
      addTearDown(controller.stopPolling);

      await controller.syncActiveReservation(); // 1번째 조회: 여전히 RUNNING
      expect(controller.isPolling, isTrue);

      await controller.syncActiveReservation(); // 2번째 조회: 활성 예약 없음(null)
      await Future<void>.delayed(Duration.zero); // 종료 시 백그라운드 동기화 대기

      expect(controller.isPolling, isFalse);
      expect(container.read(activeReservationProvider).value, isEmpty);
    });

    test('내 예약이 끝나도 룸메이트의 활성 예약은 목록에 남긴다', () async {
      const roommateReservation = ActiveReservationModel(
        id: 200,
        userId: 16,
        userName: '룸메이트',
        userRoomNumber: '420',
        machineId: 90,
        machineName: 'Dryer-4F-R1',
        status: 'RUNNING',
      );
      var roomCount = 0;
      final container = ProviderContainer(
        overrides: [
          reservationStatusRemoteDataSourceProvider.overrideWith(
            (ref) => FakeReservationStatusRemoteDataSource(
              machineStatusLoader: () async =>
                  const MachineStatusResponse(machines: [], totalCount: 0),
              activeReservationsLoader: () async {
                roomCount += 1;
                // 내 예약이 끝나면 서버 호실 목록에는 룸메이트 예약만 남는다.
                return roomCount == 1
                    ? const [runningReservation, roommateReservation]
                    : const [roommateReservation];
              },
              myActiveReservationLoader: () async => null,
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      await container.read(activeReservationProvider.future);

      final controller = container.read(reservationSyncControllerProvider);
      controller.startPolling(reservationId: runningReservation.id);
      addTearDown(controller.stopPolling);

      await controller.syncActiveReservation();
      await Future<void>.delayed(Duration.zero); // 종료 시 백그라운드 동기화 대기

      expect(controller.isPolling, isFalse);
      expect(container.read(activeReservationProvider).value, const [
        roommateReservation,
      ]);
    });

    // 리뷰 반영: 조회가 계속 실패하면(서버 장애 등) 무한히 polling하지 않고
    // 연속 실패 횟수를 세어 안전하게 중단해야 한다.
    test('활성 예약 조회가 연속으로 계속 실패하면 polling을 중단하고 오류를 알린다', () async {
      final container = ProviderContainer(
        overrides: [
          reservationStatusRemoteDataSourceProvider.overrideWith(
            (ref) => FakeReservationStatusRemoteDataSource(
              machineStatusLoader: () async =>
                  const MachineStatusResponse(machines: [], totalCount: 0),
              myActiveReservationLoader: () async {
                throw Exception('네트워크 오류');
              },
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      final controller = container.read(reservationSyncControllerProvider);
      controller.startPolling();
      addTearDown(controller.stopPolling);

      for (var i = 0; i < 4; i++) {
        await controller.syncActiveReservation();
        expect(controller.isPolling, isTrue);
      }

      await controller.syncActiveReservation();

      expect(controller.isPolling, isFalse);
      expect(
        container.read(pollingErrorProvider)?.message,
        '서버 상태가 지연되고 있습니다.',
      );
    });
  });
}
