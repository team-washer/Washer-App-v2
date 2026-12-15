/// 예약 취소 패널티 정책 수치. 취소 전 안내 문구에만 쓰고, 실제 제한은 서버가 판정한다.
///
/// 출처는 서버(Washer-Backend-v2)의 `PenaltyConstants`다. 서버 값이 바뀌면 함께 바꾼다.
library;

/// 취소 후 같은 종류의 기기를 다시 예약할 수 없는 시간(분).
/// 서버 `COOLDOWN_DURATION_MINUTES`.
const int cancelCooldownMinutes = 5;

/// [cancellationWindowHours] 안에 허용하는 최대 취소 횟수. 넘으면 호실 전체가 제한된다.
/// 서버 `MAX_CANCELLATIONS_IN_48H`.
const int maxCancellationsInWindow = 4;

/// 취소 횟수를 세는 기간이자 호실 제한이 유지되는 시간(시간).
/// 서버 `CANCELLATION_WINDOW_HOURS`.
const int cancellationWindowHours = 48;
