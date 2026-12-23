import 'package:flutter/material.dart';
import '../utils/responsive.dart';

/// Centers page content with adaptive gutters and max-width constraints on wide viewports.
class ResponsiveContainer extends StatelessWidget {
  const ResponsiveContainer({
    super.key,
    required this.child,
    this.maxWidth = 1240,
    this.padding,
    this.alignment = Alignment.topCenter,
  });

  final Widget child;
  final double maxWidth;
  final EdgeInsetsGeometry? padding;
  final AlignmentGeometry alignment;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: alignment,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: padding != null
            ? Padding(padding: padding!, child: child)
            : child,
      ),
    );
  }
}

/// Multi-column responsive wrap grid whose items keep their natural intrinsic heights.
class ResponsiveGrid extends StatelessWidget {
  const ResponsiveGrid({
    super.key,
    required this.children,
    this.smallMobileColumns = 1,
    this.largeMobileColumns = 1,
    this.tabletColumns = 2,
    this.laptopColumns = 2,
    this.desktopColumns = 3,
    this.spacing = 16,
    this.runSpacing = 16,
  });

  final List<Widget> children;
  final int smallMobileColumns;
  final int largeMobileColumns;
  final int tabletColumns;
  final int laptopColumns;
  final int desktopColumns;
  final double spacing;
  final double runSpacing;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = Responsive.gridColumns(
          constraints.maxWidth,
          smallMobile: smallMobileColumns,
          largeMobile: largeMobileColumns,
          tablet: tabletColumns,
          laptop: laptopColumns,
          desktop: desktopColumns,
        );
        final totalSpacing = spacing * (columns - 1);
        final itemWidth =
            ((constraints.maxWidth - totalSpacing) / columns).clamp(120.0, double.infinity);

        return Wrap(
          spacing: spacing,
          runSpacing: runSpacing,
          children: [
            for (final child in children)
              SizedBox(width: itemWidth, child: child),
          ],
        );
      },
    );
  }
}

/// Scrollable card list on mobile and multi-column row-paired layout on tablet/desktop.
class ResponsiveCardGrid extends StatelessWidget {
  const ResponsiveCardGrid({
    super.key,
    required this.itemCount,
    required this.itemBuilder,
    this.smallMobileColumns = 1,
    this.largeMobileColumns = 1,
    this.tabletColumns = 2,
    this.laptopColumns = 2,
    this.desktopColumns = 2,
    this.maxWidth = 1240,
    this.spacing = 16,
    this.runSpacing,
    this.bottomPadding = 24,
    this.topPadding = 16,
  });

  final int itemCount;
  final Widget Function(BuildContext context, int index) itemBuilder;
  final int smallMobileColumns;
  final int largeMobileColumns;
  final int tabletColumns;
  final int laptopColumns;
  final int desktopColumns;
  final double maxWidth;
  final double spacing;
  final double? runSpacing;
  final double bottomPadding;
  final double topPadding;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final horizontal = Responsive.horizontalPaddingForWidth(
          constraints.maxWidth,
        );
        final columns = Responsive.gridColumns(
          constraints.maxWidth,
          smallMobile: smallMobileColumns,
          largeMobile: largeMobileColumns,
          tablet: tabletColumns,
          laptop: laptopColumns,
          desktop: desktopColumns,
        );

        final rowCount = (itemCount / columns).ceil();
        return Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: maxWidth),
            child: ListView.builder(
              padding: EdgeInsets.fromLTRB(
                horizontal,
                topPadding,
                horizontal,
                bottomPadding,
              ),
              itemCount: rowCount,
              itemBuilder: (context, rowIndex) {
                if (columns == 1) {
                  return itemBuilder(context, rowIndex);
                }
                final firstIndex = rowIndex * columns;
                return Padding(
                  padding: EdgeInsets.only(bottom: runSpacing ?? spacing),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (int col = 0; col < columns; col++) ...[
                        if (col > 0) SizedBox(width: spacing),
                        Expanded(
                          child: firstIndex + col < itemCount
                              ? itemBuilder(context, firstIndex + col)
                              : const SizedBox.shrink(),
                        ),
                      ],
                    ],
                  ),
                );
              },
            ),
          ),
        );
      },
    );
  }
}

/// Viewport-safe dialog shell that prevents overflow on small screens and over-stretching on desktop.
class ResponsiveDialog extends StatelessWidget {
  const ResponsiveDialog({
    super.key,
    required this.child,
    this.maxWidth = 540,
    this.maxHeightFactor = 0.88,
    this.borderRadius = 20,
    this.scrollable = true,
  });

  final Widget child;
  final double maxWidth;
  final double maxHeightFactor;
  final double borderRadius;
  final bool scrollable;

  @override
  Widget build(BuildContext context) {
    final constraints = Responsive.dialogConstraints(
      context,
      maxWidth: maxWidth,
      maxHeightFactor: maxHeightFactor,
    );
    return Dialog(
      insetPadding: Responsive.dialogInsetPadding(context),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(borderRadius),
      ),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          minWidth: constraints.maxWidth,
          maxWidth: constraints.maxWidth,
          maxHeight: constraints.maxHeight,
        ),
        child: scrollable ? SingleChildScrollView(child: child) : child,
      ),
    );
  }
}

/// Action button layout that sits horizontally when wide enough and wraps/stacks cleanly on narrow mobile.
class ResponsiveActionRow extends StatelessWidget {
  const ResponsiveActionRow({
    super.key,
    required this.children,
    this.minInlineWidth = 380,
    this.spacing = 8,
    this.minButtonHeight = 44,
  });

  final List<Widget> children;
  final double minInlineWidth;
  final double spacing;
  final double minButtonHeight;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth >= minInlineWidth) {
          return Row(
            children: [
              for (int i = 0; i < children.length; i++) ...[
                if (i > 0) SizedBox(width: spacing),
                Expanded(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minHeight: minButtonHeight),
                    child: children[i],
                  ),
                ),
              ],
            ],
          );
        }
        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: [
            for (final child in children)
              ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: minButtonHeight,
                  minWidth: children.length <= 2
                      ? (constraints.maxWidth - spacing) / 2 - 1
                      : 120,
                ),
                child: child,
              ),
          ],
        );
      },
    );
  }
}
