/// Shared global motion timing multiplier.
///
/// 1.0 is the default duration. Larger values make animations slower.
class MotionTiming {
  MotionTiming._();

  static double scale = 1.0;

  static int milliseconds(int value) => (value * scale).round();
}
