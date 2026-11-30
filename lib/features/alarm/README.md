# alarm

서버 알림(세탁 완료, 고장, 자동 취소 등) 목록을 보여주고, FCM 토큰을 서버에 등록·삭제하는 모듈입니다.

## 기능

- 알림 화면: 알림을 최신순으로 정렬해 날짜별로 묶어 보여줍니다.
- 알림 뱃지: 확인 전 알림이 있을 때 앱바 알림 아이콘에 파란 점(`MainShell`이 `alarmProvider.hasUnread`를 구독)
- 알림 카드: 확인 전 알림은 제목 옆에 파란 점, 확인한 알림은 점 없음
- 알림 기록은 서버에 남겨 둡니다. 화면을 벗어나면 보이던 알림을 '확인함'으로 기록합니다(마지막 확인 알림 ID를 기기에 저장).
- FCM 토큰 등록(로그인 시)·삭제(로그아웃 시). `auth`가 `AlarmRepository`를 통해 호출합니다.

## 구조

```
alarm/
  data/
    data_sources/alarm_data_source.dart     # Retrofit AlarmApiService + AlarmDataSource
    data_sources/alarm_read_store.dart      # 마지막 확인 알림 ID 저장(flutter_secure_storage)
    models/
      alarm_type.dart                        # 서버 알림 종류 enum (+ unknown 폴백)
      local/alarm_model.dart                 # 화면용 알림 한 건
      response/alarm_list_response.dart      # GET notifications 응답
    repositories/alarm_repository.dart       # 응답 → AlarmModel 변환, FCM 토큰 처리
  presentation/
    providers/alarm_provider.dart            # AlarmNotifier (목록 조회·화면 이탈 시 확인 처리)
    states/alarm_state.dart                  # AlarmStatus(initial/loading/success/error) + 목록 + 마지막 확인 ID(isUnread·hasUnread)
    screens/alarm_screen.dart
    widgets/                                 # alarm_list(+ _AlarmListBody), alarm_date_section(+ _AlarmDateDivider), alarm_card(테스트에서 직접 써서 public 유지)
```

## 레이어

| 레이어 | 클래스 | 역할 |
| --- | --- | --- |
| data source | `AlarmDataSource` / `AlarmApiService` | API 호출. 응답이 `data`로 감싸져 있든 아니든 파싱 |
| repository | `AlarmRepository` | `Notifications` → `AlarmModel` 변환. 삭제·FCM 관련 실패는 로그만 남기고 던지지 않음 |
| local store | `AlarmReadStore` (`alarmReadStoreProvider`) | 마지막 확인 알림 ID 읽기·쓰기·삭제. 저장소 오류는 로그만 남김 |
| provider | `alarmProvider` (`AlarmNotifier`) | `guardApiCall`로 조회, `AlarmState` 갱신 |
| UI | `AlarmScreen` → `AlarmList` → `_AlarmListBody` | 상태별 화면(안내/로딩/오류+재시도/목록) |

## API

| 메서드 | 경로 | 용도 |
| --- | --- | --- |
| GET | `notifications` | 알림 목록 |
| DELETE | `notifications` | 알림 전체 삭제 (정의만 남아 있고 현재 앱에서 호출하지 않음) |
| POST | `notifications/fcm-token` | FCM 토큰 등록 (`{token}`) |
| DELETE | `notifications/fcm-token` | FCM 토큰 삭제 |

## 동작 흐름

**목록 조회**

```
_HomeBody 진입 / AlarmList initState
  → AlarmNotifier.fetchAlarmList()        # 이미 로드했으면 force 없이는 다시 부르지 않음
  → AlarmRepository.fetchAlarms()
  → AlarmDataSource.getAlarmList()        # GET notifications
  → (세션에서 처음 조회할 때) AlarmReadStore.readLastSeenId()
  → AlarmState(status: success, alarms, lastSeenAlarmId)   # MainShell 뱃지, _AlarmListBody가 구독
```

- 홈 화면을 당겨서 새로고침하면 `fetchAlarmList(force: true)`로 다시 불러옵니다.

**화면 이탈 시 확인 처리**

```
AlarmList.dispose
  → AlarmNotifier.markAllSeenOnLeave()
  → _hasLoaded = false                    # 다음 진입 시 새로 조회
  → 목록의 가장 큰 숫자 ID가 lastSeenAlarmId보다 크면
      AlarmReadStore.writeLastSeenId() → (세션이 그대로면) state.lastSeenAlarmId 갱신
```

- 서버 알림은 지우지 않으므로 다시 들어오면 이전 기록이 그대로 보입니다.
- '확인 전' = ID가 `lastSeenAlarmId`보다 큰 알림. 한 번도 확인하지 않았으면(null) 모두 확인 전입니다. ID가 숫자가 아니면 확인한 것으로 봅니다.
- 화면에 머무는 동안은 점이 유지되고, 떠나는 순간 앱바 뱃지가 꺼집니다.
- 조회 응답은 가장 최근에 시작한 조회의 것만 반영합니다. 화면을 떠나기 전에 시작한 조회가 늦게 성공하면 그 사이 생긴 알림은 확인 전으로 남고, 로드 플래그는 다시 세우지 않아 다음 진입에서 새로 조회합니다.
- 세션이 바뀌면 상태를 비우고 다음 조회에서 저장된 확인 ID를 다시 읽습니다. 로그아웃 시 `auth`가 `AlarmReadStore.clear()`로 저장값을 지웁니다.

**FCM 토큰** (`auth`에서 호출)

- 로그인 성공: `registerCurrentFcmToken()` → `NotificationService.ensureFcmToken()` → `POST notifications/fcm-token`
- 로그아웃: `deleteFcmToken()` → `DELETE notifications/fcm-token` → 로컬 저장 토큰 삭제 → `AlarmReadStore.clear()`

## 의존성

- 사용: `core/network`(dio, `guardApiCall`, 응답 파서, `secureStorageProvider`), `core/notifications`(`NotificationService`), `core/utils`(`DateTimeFormatter`, `AppLogger`), `shared/theme`, `shared/ui/indicators/status_dot`
- 이 모듈을 쓰는 곳: `auth`(`AlarmRepository`, `AlarmReadStore`), `home`(`alarmProvider` 조회), `shared/ui/layout/main_shell.dart`(뱃지), `core/router`(`AlarmScreen`)

## 주의사항

- 알림 화면은 탭마다 하위 경로(`/home/alarm`, `/washer/alarm`, `/dryer/alarm`)로 열립니다. `RoutePaths.alarmSubRoute` 참고
- 서버가 새 알림 타입을 추가해도 목록이 깨지지 않도록 `AlarmType.unknown`으로 폴백합니다. 새 타입을 지원하려면 `alarm_type.dart`와 `AlarmCard._titleFor`를 함께 수정합니다.
- 서버는 세탁기·건조기에 같은 `COMPLETION`·`MALFUNCTION` 타입을 쓰고 기기 종류를 내려주지 않습니다. 그래서 두 타입의 카드 제목은 `이용 완료`·`기기 이상`처럼 기기 종류와 무관한 문구로 표시합니다.
- `dispose`에서는 `ref`를 쓸 수 없어서 `initState`에서 notifier를 미리 캡처해 둡니다.
- `markAllSeenOnLeave`는 `dispose`(위젯 트리 정리 중)에서 불리므로 state를 동기적으로 바꾸면 안 됩니다. Riverpod이 예외를 던져 저장까지 건너뜁니다. 저장소 쓰기를 기다린 뒤에 state를 바꿉니다.

## 테스트

- `test/features/alarm/alarm_type_test.dart`
- `test/features/alarm/alarm_provider_test.dart` (기록 유지, 확인 전·후 구분, 저장된 확인 ID 복원, 세션 전환, 이탈 전 조회의 늦은 응답 포함)
- `test/features/alarm/alarm_card_test.dart` (제목, 확인 전·후 점 표시)
- `test/features/alarm/alarm_list_test.dart` (화면 이탈 시 예외 없이 확인 기록 저장)
