import 'package:flutter/material.dart';

import '../../ui/motion/expressive_motion.dart';

/// Compatibility for screens already using the shared spring.
final expressiveSpring = ExpressiveMotion.spring;

void moveWithExpressiveSpring(
  AnimationController controller,
  double target, {
  required bool reduceMotion,
}) => ExpressiveMotion.move(controller, target, reduceMotion: reduceMotion);
