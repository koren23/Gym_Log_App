import 'package:flutter/material.dart';

/// HSL lightness used for the home-screen widget's dark variant of a light
/// theme.
const double kWidgetDarkLightness = 0.18;

/// [color] with its HSL lightness set to [lightness] (hue/saturation kept).
Color withLightness(Color color, double lightness) => HSLColor.fromColor(
  color,
).withLightness(lightness.clamp(0.0, 1.0)).toColor();

Color lightenColor(Color color, double amount) {
  final hsl = HSLColor.fromColor(color);
  return hsl.withLightness((hsl.lightness + amount).clamp(0.0, 1.0)).toColor();
}
