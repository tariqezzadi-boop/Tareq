import 'package:flutter/material.dart';
import '../../core/responsive/device_adaptation.dart';
import 'telegram_bottom_nav_bar.dart';

class BottomDock extends StatelessWidget {
  final int currentTabIndex;
  final bool isVip;
  final bool isArabic;
  final ValueChanged<int> onTabTapped;

  const BottomDock({
    super.key,
    required this.currentTabIndex,
    required this.isVip,
    required this.isArabic,
    required this.onTabTapped,
  });

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).padding.bottom;
    final adapt = DeviceAdaptation.of(context);
    final margin = adapt.dockMargin;
    return Positioned(
      left: margin,
      right: margin,
      bottom: margin + bottomInset,
      child: TelegramBottomNavBar(
        currentIndex: currentTabIndex,
        isVip: isVip,
        isArabic: isArabic,
        onTap: onTabTapped,
      ),
    );
  }
}
