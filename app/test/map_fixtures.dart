import 'package:flutter/widgets.dart';
import 'package:park_n_charge/shared/map_view.dart';

/// Wraps a widget subtree so tests render the deterministic Google-styled
/// interactive map surface without requiring native platform map channels.
Widget withPreviewMap(Widget child, {bool forceUnavailable = false}) =>
    MapSurfaceScope(
      useInteractivePreview: !forceUnavailable,
      forceUnavailable: forceUnavailable,
      child: child,
    );
