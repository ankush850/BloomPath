/// Rounding a fraction such as 199/200 must not imply completion.
String progressPercent(double fraction) =>
    fraction >= 1 ? '100%' : '${(fraction * 100).round().clamp(0, 99)}%';
