import 'package:flutter/rendering.dart';

/// Corner radius tokens.
abstract final class AppRadii {
  static const double sm = 8;
  static const double base = 12;
  static const double iconBox = 14;
  static const double md = 16;
  static const double card = 20;
  static const double lg = 24;
  static const double sheet = 28;
  static const double full = 9999;

  static const BorderRadius smRadius = BorderRadius.all(Radius.circular(sm));
  static const BorderRadius baseRadius = BorderRadius.all(
    Radius.circular(base),
  );
  static const BorderRadius iconBoxRadius = BorderRadius.all(
    Radius.circular(iconBox),
  );
  static const BorderRadius mdRadius = BorderRadius.all(Radius.circular(md));
  static const BorderRadius cardRadius = BorderRadius.all(
    Radius.circular(card),
  );
  static const BorderRadius lgRadius = BorderRadius.all(Radius.circular(lg));
  static const BorderRadius fullRadius = BorderRadius.all(
    Radius.circular(full),
  );

  /// Top-rounded corners for bottoms sheets and overlapping content sheets.
  static const BorderRadius sheetRadius = BorderRadius.vertical(
    top: Radius.circular(sheet),
  );

  /// Bottom-rounded corners for gradient headers.
  static const BorderRadius headerBottomRadius = BorderRadius.vertical(
    bottom: Radius.circular(sheet),
  );
}
