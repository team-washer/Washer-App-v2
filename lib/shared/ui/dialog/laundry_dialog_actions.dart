import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:washer/core/constants/reservation_durations.dart';
import 'package:washer/core/utils/date_time_formatter.dart';
import 'package:washer/shared/ui/dialog/dialog_action.dart';
import 'package:washer/features/reservation/data/models/local/active_reservation_model.dart';
import 'package:washer/features/reservation/data/models/remote/cancel_reservation_response.dart';
import 'package:washer/features/reservation/presentation/providers/reservation_action_provider.dart';
import 'package:washer/features/reservation/presentation/providers/reservation_error_mapper.dart';
import 'package:washer/features/reservation/presentation/providers/reservation_exceptions.dart';

/// 세탁기/건조기 관련(예약·예약 취소) 비동기 액션 정의 모음.
///
/// 고장 신고 액션은 report feature의 `ReportDialogActions`에 있다.
///
/// 액션의 provider 호출·성공 판정·메시지를 여기 한 곳에서만 정의한다.
/// 동작이나 문구를 바꿀 때 이 파일만 고치면 모든 호출부에 반영된다.
abstract final class LaundryDialogActions {
  /// 기기 예약. 성공 시 생성된 예약 모델, 실패 시 null을 반환한다.
  static DialogAction<ActiveReservationModel?> reserve({
    required String machineName,
    required int machineId,
  }) {
    return DialogAction<ActiveReservationModel?>(
      run: (container) => container
          .read(reservationActionProvider.notifier)
          .reserve(
            machineId: machineId,
          ),
      isSuccess: (reservation) => reservation != null,
      successMessage:
          '$machineName 예약이 완료되었습니다\n'
          '$reservationExpiryMinutes분 동안 기기 연결을 확인합니다',
      fallbackMessage: '예약에 실패했습니다. 다시 시도해주세요.',
      failureError: (container) =>
          _failureError(container, ReservationAction.reserve),
      noticeMessage: _inProgressMessage,
      logName: 'ReserveAction',
      showLoading: true,
    );
  }

  /// 예약 취소. 성공 시 서버 응답, 실패 시 null을 반환한다.
  static DialogAction<CancelReservationResponse?> cancelReservation({
    required int reservationId,
  }) {
    return DialogAction<CancelReservationResponse?>(
      run: (container) => container
          .read(reservationActionProvider.notifier)
          .cancel(
            reservationId: reservationId,
          ),
      isSuccess: (response) => response != null,
      successMessage: _cancelledMessage,
      successMessageOf: cancelSuccessMessage,
      fallbackMessage: '예약 취소에 실패했습니다.',
      failureError: (container) =>
          _failureError(container, ReservationAction.cancel),
      noticeMessage: _inProgressMessage,
      logName: 'CancelReservationAction',
    );
  }

  static const _cancelledMessage = '예약이 취소되었어요.';

  /// 취소 응답의 패널티 정보를 반영한 성공 문구.
  ///
  /// 만료 시각이 없거나 이미 지났으면 시각을 추측하지 않고 일반 안내만 한다.
  /// 응답에는 호실 제한 정보가 없으므로 "이후 예약할 수 있다"고 단정하지 않는다.
  @visibleForTesting
  static String cancelSuccessMessage(CancelReservationResponse? response) {
    if (response == null || !response.penaltyApplied) {
      return _cancelledMessage;
    }

    final expiresAt = DateTimeFormatter.parseServerDateTime(
      response.penaltyExpiresAt,
    );
    if (expiresAt == null || !expiresAt.isAfter(DateTime.now())) {
      return '$_cancelledMessage\n같은 종류의 기기는 잠시 예약이 제한돼요.';
    }

    final until = DateTimeFormatter.formatToHourMinute(
      _ceilToMinute(expiresAt),
    );
    return '$_cancelledMessage\n같은 종류의 기기는 $until까지 예약이 제한돼요.';
  }

  /// 안내한 시각에 바로 시도해도 막히지 않도록 분 단위로 올림한다.
  static DateTime _ceilToMinute(DateTime value) {
    final remainder =
        value.microsecondsSinceEpoch % Duration.microsecondsPerMinute;
    return remainder == 0
        ? value
        : value.add(
            Duration(microseconds: Duration.microsecondsPerMinute - remainder),
          );
  }

  /// 예약 액션의 실패를 원인별 문구로 바꾼다. 실패 정보가 없으면 null(기본 문구 토스트).
  static Object? _failureError(
    ProviderContainer container,
    ReservationAction action,
  ) {
    final error = container.read(reservationActionProvider).error;
    if (error == null) {
      return null;
    }
    return reservationErrorToAppException(error, action: action);
  }

  /// 다른 예약·취소가 진행 중이라 거절된 요청은 실패가 아니므로 안내 문구를 돌려준다.
  static String? _inProgressMessage(Object error) =>
      error is ReservationActionInProgressException ? error.userMessage : null;
}
