import 'package:flutter/widgets.dart';

/// Device viewport categories for XChangeHub's responsive layout system.
enum DeviceSize {
  /// Small mobile: 320px – 480px
  smallMobile,

  /// Large mobile: 481px – 767px
  largeMobile,

  /// Tablet: 768px – 1023px
  tablet,

  /// Laptop: 1024px – 1439px
  laptop,

  /// Desktop: 1440px+
  desktop,
}

/// Centralized responsive breakpoints matching XChangeHub's web & mobile targets.
abstract final class ResponsiveBreakpoints {
  static const double smallMobileMax = 480.0;
  static const double largeMobileMax = 767.0;
  static const double tabletMin = 768.0;
  static const double tabletMax = 1023.0;
  static const double laptopMin = 1024.0;
  static const double laptopMax = 1439.0;
  static const double desktopMin = 1440.0;
}

/// Centralized helper for breakpoint classification, adaptive spacing, grid columns,
/// and viewport-safe constraints.
abstract final class Responsive {
  static DeviceSize deviceForWidth(double width) {
    if (width <= ResponsiveBreakpoints.smallMobileMax) {
      return DeviceSize.smallMobile;
    }
    if (width <= ResponsiveBreakpoints.largeMobileMax) {
      return DeviceSize.largeMobile;
    }
    if (width <= ResponsiveBreakpoints.tabletMax) {
      return DeviceSize.tablet;
    }
    if (width <= ResponsiveBreakpoints.laptopMax) {
      return DeviceSize.laptop;
    }
    return DeviceSize.desktop;
  }

  static DeviceSize of(BuildContext context) =>
      deviceForWidth(MediaQuery.sizeOf(context).width);

  static bool isSmallMobile(BuildContext context) =>
      of(context) == DeviceSize.smallMobile;

  static bool isLargeMobile(BuildContext context) =>
      of(context) == DeviceSize.largeMobile;

  static bool isMobile(BuildContext context) {
    final device = of(context);
    return device == DeviceSize.smallMobile || device == DeviceSize.largeMobile;
  }

  static bool isTablet(BuildContext context) =>
      of(context) == DeviceSize.tablet;

  static bool isLaptop(BuildContext context) =>
      of(context) == DeviceSize.laptop;

  static bool isDesktop(BuildContext context) =>
      of(context) == DeviceSize.desktop;

  static bool isWide(BuildContext context) =>
      MediaQuery.sizeOf(context).width >= ResponsiveBreakpoints.laptopMin;

  /// Adaptive horizontal gutter padding by viewport width.
  static double horizontalPaddingForWidth(double width) {
    if (width <= 360) return 12.0;
    if (width <= ResponsiveBreakpoints.smallMobileMax) return 16.0;
    if (width <= ResponsiveBreakpoints.largeMobileMax) return 20.0;
    if (width <= ResponsiveBreakpoints.tabletMax) return 24.0;
    if (width <= ResponsiveBreakpoints.laptopMax) return 32.0;
    return 40.0;
  }

  static EdgeInsets pagePadding(
    BuildContext context, {
    double top = 16,
    double bottom = 24,
  }) {
    final horizontal = horizontalPaddingForWidth(
      MediaQuery.sizeOf(context).width,
    );
    return EdgeInsets.fromLTRB(horizontal, top, horizontal, bottom);
  }

  /// Maximum content width for centered SaaS layouts on large screens.
  static double maxContentWidth(
    double width, {
    double laptopMax = 1120.0,
    double desktopMax = 1280.0,
  }) {
    if (width >= ResponsiveBreakpoints.desktopMin) return desktopMax;
    if (width >= ResponsiveBreakpoints.laptopMin) return laptopMax;
    return double.infinity;
  }

  /// Returns column count based on centralized device breakpoints.
  static int gridColumns(
    double width, {
    int smallMobile = 1,
    int largeMobile = 1,
    int tablet = 2,
    int laptop = 2,
    int desktop = 3,
  }) {
    switch (deviceForWidth(width)) {
      case DeviceSize.smallMobile:
        return smallMobile;
      case DeviceSize.largeMobile:
        return largeMobile;
      case DeviceSize.tablet:
        return tablet;
      case DeviceSize.laptop:
        return laptop;
      case DeviceSize.desktop:
        return desktop;
    }
  }

  /// Viewport-aware inset padding for dialogs on small screens.
  static EdgeInsets dialogInsetPadding(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    if (width <= ResponsiveBreakpoints.smallMobileMax) {
      return const EdgeInsets.symmetric(horizontal: 12, vertical: 20);
    }
    return const EdgeInsets.symmetric(horizontal: 24, vertical: 24);
  }

  /// Adaptive dialog constraints guaranteeing dialogs never exceed the viewport.
  static BoxConstraints dialogConstraints(
    BuildContext context, {
    double maxWidth = 540,
    double maxHeightFactor = 0.88,
  }) {
    final size = MediaQuery.sizeOf(context);
    final inset = dialogInsetPadding(context);
    final availableWidth = (size.width - inset.horizontal).clamp(260.0, maxWidth);
    final availableHeight =
        (size.height - inset.vertical) * maxHeightFactor;
    return BoxConstraints(
      maxWidth: availableWidth,
      maxHeight: availableHeight.clamp(240.0, size.height),
    );
  }
}
