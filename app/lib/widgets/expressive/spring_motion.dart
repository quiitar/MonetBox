import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';

/// One motion profile for connection states and primary navigation.
final expressiveSpring = SpringDescription.withDurationAndBounce(
  duration: const Duration(milliseconds: 520),
  bounce: .19,
);

void moveWithExpressiveSpring(
  AnimationController controller,
  double target, {
  required bool reduceMotion,
}) {
  if (reduceMotion) {
    controller.value = target;
    return;
  }
  controller.animateWith(
    SpringSimulation(
      expressiveSpring,
      controller.value,
      target,
      controller.velocity,
    ),
  );
}
