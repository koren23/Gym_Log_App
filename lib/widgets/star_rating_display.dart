import 'package:flutter/material.dart';

/// Read-only row of five stars (half-star steps), the display twin of
/// `StarRatingInput`.
class StarRatingDisplay extends StatelessWidget {
  const StarRatingDisplay({super.key, required this.value, this.size = 22});

  final double value;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: List.generate(5, (i) {
        final star = i + 1;
        final icon = value >= star
            ? Icons.star
            : value >= star - 0.5
            ? Icons.star_half
            : Icons.star_border;
        return Icon(icon, size: size, color: Colors.amber);
      }),
    );
  }
}
