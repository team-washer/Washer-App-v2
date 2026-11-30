import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:washer/core/network/dio_client.dart';
import 'package:washer/core/utils/app_logger.dart';

/// 마지막으로 확인한 알림 ID를 기기에 저장한다.
///
/// 서버 알림 응답에는 읽음 여부가 없으므로, 이 값보다 ID가 큰 알림을
/// '확인 전'으로 본다. 저장소 오류는 로그만 남기고 밖으로 던지지 않는다.
class AlarmReadStore {
  const AlarmReadStore(this._storage);

  static const _lastSeenIdKey = 'alarm_last_seen_id';

  final FlutterSecureStorage _storage;

  /// 저장된 값이 없거나 읽지 못하면 null.
  Future<int?> readLastSeenId() async {
    try {
      final value = await _storage.read(key: _lastSeenIdKey);
      return value == null ? null : int.tryParse(value);
    } catch (error, stackTrace) {
      AppLogger.error(
        'Failed to read last seen alarm id.',
        name: 'AlarmReadStore',
        error: error,
        stackTrace: stackTrace,
      );
      return null;
    }
  }

  Future<void> writeLastSeenId(int id) async {
    try {
      await _storage.write(key: _lastSeenIdKey, value: id.toString());
    } catch (error, stackTrace) {
      AppLogger.error(
        'Failed to write last seen alarm id.',
        name: 'AlarmReadStore',
        error: error,
        stackTrace: stackTrace,
      );
    }
  }

  Future<void> clear() async {
    try {
      await _storage.delete(key: _lastSeenIdKey);
    } catch (error, stackTrace) {
      AppLogger.error(
        'Failed to clear last seen alarm id.',
        name: 'AlarmReadStore',
        error: error,
        stackTrace: stackTrace,
      );
    }
  }
}

final alarmReadStoreProvider = Provider<AlarmReadStore>((ref) {
  return AlarmReadStore(ref.watch(secureStorageProvider));
});
