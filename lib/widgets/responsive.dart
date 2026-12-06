import 'package:flutter/material.dart';

/// Layout helpers so every screen fits any device:
///   * portrait (e.g. the 155 mm × 240 mm class tablets held upright): one column, stacked;
///   * landscape / wide screens: the page spreads over the whole width, in 2–3 columns.
///
/// Rules of thumb used by the screens:
///   * [AdaptiveGrid] for lists of cards (menus, badges, lessons): as many columns as fit.
///   * [SplitView] for "question | answers" or "preview | settings": side by side when wide,
///     stacked when narrow.
///   * `context.isWide` to pick bigger or smaller sizes.
extension ResponsiveContext on BuildContext {
  Size get screenSize => MediaQuery.sizeOf(this);

  /// Wider than tall (tablet turned sideways, computer screen).
  bool get isLandscape => screenSize.width > screenSize.height;

  /// Enough room for two columns side by side (≥ 900 logical pixels).
  bool get isWide => screenSize.width >= 900;

  /// A phone held upright (< 520 logical pixels wide).
  bool get isNarrow => screenSize.width < 520;

  /// A short screen (a phone or small tablet sideways): use smaller pictures and gaps.
  bool get isShort => screenSize.height < 640;
}

/// The widest the page content gets: one comfortable column in portrait, the whole
/// screen (up to 1400) in landscape.
double pageMaxWidth(BuildContext context) => context.isLandscape && context.isWide ? 1400 : 820;

/// Puts [children] in as many columns as fit, each at least [minItemWidth] wide
/// (at most [maxColumns]). Items keep their own height; rows wrap.
class AdaptiveGrid extends StatelessWidget {
  const AdaptiveGrid({
    super.key,
    required this.children,
    this.minItemWidth = 340,
    this.maxColumns = 3,
    this.spacing = 24,
    this.runSpacing,
  });

  final List<Widget> children;
  final double minItemWidth;
  final int maxColumns;
  final double spacing;
  final double? runSpacing;

  /// How many columns fit in [width].
  static int columnsFor(double width, double minItemWidth, int maxColumns, double spacing) =>
      ((width + spacing) / (minItemWidth + spacing)).floor().clamp(1, maxColumns);

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        final cols = columnsFor(box.maxWidth, minItemWidth, maxColumns, spacing);
        if (cols == 1) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < children.length; i++) ...[
                if (i > 0) SizedBox(height: runSpacing ?? spacing),
                children[i],
              ],
            ],
          );
        }
        // Rounded down a little so rounding never pushes the last card of a row to the next row.
        final itemWidth = ((box.maxWidth - spacing * (cols - 1)) / cols).floorToDouble() - 0.5;
        return Wrap(
          spacing: spacing,
          runSpacing: runSpacing ?? spacing,
          children: [for (final c in children) SizedBox(width: itemWidth, child: c)],
        );
      },
    );
  }
}

/// Two panes: side by side when there is room ([minWidth]), else [start] above [end].
class SplitView extends StatelessWidget {
  const SplitView({
    super.key,
    required this.start,
    required this.end,
    this.startFlex = 1,
    this.endFlex = 1,
    this.minWidth = 860,
    this.spacing = 28,
    this.crossAxisAlignment = CrossAxisAlignment.start,
  });

  final Widget start;
  final Widget end;
  final int startFlex;
  final int endFlex;

  /// The narrowest width at which the panes sit side by side.
  final double minWidth;
  final double spacing;

  /// Alignment of the two panes when side by side (start = top).
  final CrossAxisAlignment crossAxisAlignment;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        if (box.maxWidth >= minWidth) {
          return Row(
            crossAxisAlignment: crossAxisAlignment,
            children: [
              Expanded(flex: startFlex, child: start),
              SizedBox(width: spacing),
              Expanded(flex: endFlex, child: end),
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [start, SizedBox(height: spacing), end],
        );
      },
    );
  }
}

/// A vertical list with even gaps (used inside the panes of a [SplitView]).
class GapColumn extends StatelessWidget {
  const GapColumn({super.key, required this.children, this.gap = 22});

  final List<Widget> children;
  final double gap;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < children.length; i++) ...[
          if (i > 0) SizedBox(height: gap),
          children[i],
        ],
      ],
    );
  }
}
