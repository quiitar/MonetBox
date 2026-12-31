import 'package:flutter/material.dart';

import '../../models/home_design.dart';

/// The selected visual system carries no networking or controller state.
@immutable
class ClientDesign extends ThemeExtension<ClientDesign> {
  const ClientDesign(this._design);
  final HomeDesign _design;

  HomeDesign get design => _design.canonical;

  static HomeDesign of(BuildContext context) =>
      Theme.of(context).extension<ClientDesign>()?.design ??
      HomeDesign.standard;

  @override
  bool operator ==(Object other) =>
      other is ClientDesign && other.design == design;

  @override
  int get hashCode => design.hashCode;

  @override
  ClientDesign copyWith({HomeDesign? design}) =>
      ClientDesign(design ?? this.design);

  @override
  ClientDesign lerp(covariant ClientDesign? other, double t) =>
      other != null && t >= 0.5 ? other : this;
}
