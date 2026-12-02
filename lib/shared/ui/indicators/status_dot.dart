import 'package:flutter/material.dart';
import 'package:washer/shared/theme/washer_color.dart';

/// [StatusDot]에서 쓸 수 있는 색상 종류.
enum StatusDotColor { red, blue }

/// [StatusDotColor]를 실제 [Color]로 변환한다.
extension StatusDotColorX on StatusDotColor {
  Color get toColor {
    switch (this) {
      case StatusDotColor.red:
        return WasherColor.errorColor;
      case StatusDotColor.blue:
        return WasherColor.mainColor500;
    }
  }
}

/// 알림 유무·필수 표시 등에 쓰는 원형 점. 기본 4px.
class StatusDot extends StatelessWidget {
  final StatusDotColor color;

  /// 점의 지름. 필수 표시처럼 작게 쓰는 곳은 기본값을 쓴다.
  final double size;

  /// 알림(확인 전) 표시용 지름.
  static const double notificationSize = 8;

  const StatusDot({super.key, required this.color, this.size = 4});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: color.toColor, shape: BoxShape.circle),
    );
  }
}
