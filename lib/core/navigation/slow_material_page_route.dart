import 'package:flutter/material.dart';
import 'motion_timing.dart';

/// Shared slower route transition used by app-wide page navigation.
class SlowMaterialPageRoute<T> extends MaterialPageRoute<T> {
  SlowMaterialPageRoute({
    required super.builder,
    super.settings,
    super.maintainState,
    super.fullscreenDialog,
  });

  @override
  Duration get transitionDuration =>
      Duration(milliseconds: MotionTiming.milliseconds(620));

  @override
  Duration get reverseTransitionDuration =>
      Duration(milliseconds: MotionTiming.milliseconds(480));
}
