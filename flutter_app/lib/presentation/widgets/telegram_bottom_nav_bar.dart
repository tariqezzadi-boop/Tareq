import 'package:flutter/material.dart';
import '../../core/responsive/device_adaptation.dart';
import '../../core/theme/app_theme.dart';

class TelegramBottomNavBar extends StatelessWidget {
  final int currentIndex;
  final bool isVip;
  final bool isArabic;
  final ValueChanged<int> onTap;

  const TelegramBottomNavBar({
    super.key,
    required this.currentIndex,
    required this.isVip,
    required this.isArabic,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final adapt = DeviceAdaptation.of(context);
    final borderWidth = adapt.snap(1.0).clamp(0.5, 1.5);
    final radius = adapt.dp(30).clamp(24.0, 34.0);

    return RepaintBoundary(
      child: MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: adapt.tightTextScaler),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(radius),
          child: Container(
            padding: EdgeInsets.symmetric(
              horizontal: adapt.dp(8).clamp(6.0, 12.0),
              vertical: adapt.dp(8).clamp(6.0, 10.0),
            ),
            decoration: BoxDecoration(
              color: colors.surface.withOpacity(0.97),
              borderRadius: BorderRadius.circular(radius),
              border: Border.all(color: colors.border, width: borderWidth),
              boxShadow: [
                BoxShadow(
                  color: colors.isDark
                      ? Colors.black.withOpacity(0.55)
                      : Colors.black.withOpacity(0.10),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                // 1. LEFT TAB: Subscriptions $2
                _buildNavItem(
                  colors: colors,
                  adapt: adapt,
                  index: 0,
                  icon: Icons.auto_awesome,
                  label: isArabic ? (isVip ? 'VIP مفعل' : 'اشتراكات \$2') : (isVip ? 'VIP Active' : 'Subscribe \$2'),
                  badge: '\$2',
                ),

                // 2. CENTER-LEFT: Home
                _buildNavItem(
                  colors: colors,
                  adapt: adapt,
                  index: 1,
                  icon: Icons.home_rounded,
                  label: isArabic ? 'الرئيسية' : 'Home',
                  isCenter: true,
                ),

                // 3. CENTER-RIGHT: Playlists (Next to Home)
                _buildNavItem(
                  colors: colors,
                  adapt: adapt,
                  index: 2,
                  icon: Icons.library_music_outlined,
                  label: isArabic ? 'قوائم التشغيل' : 'Playlists',
                ),

                // 4. RIGHT TAB: Settings
                _buildNavItem(
                  colors: colors,
                  adapt: adapt,
                  index: 3,
                  icon: Icons.settings_outlined,
                  label: isArabic ? 'الإعدادات' : 'Settings',
                ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildNavItem({
    required AppColors colors,
    required DeviceAdaptation adapt,
    required int index,
    required IconData icon,
    required String label,
    String? badge,
    bool isCenter = false,
  }) {
    final isSelected = currentIndex == index;
    final activeText = colors.isDark ? Colors.white : colors.accent;
    final borderWidth = adapt.snap(1.0).clamp(0.5, 1.5);

    return Expanded(
      child: GestureDetector(
        onTap: () => onTap(index),
        behavior: HitTestBehavior.opaque,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: EdgeInsets.symmetric(
            horizontal: adapt.dp(4).clamp(2.0, 6.0),
            vertical: adapt.dp(6).clamp(4.0, 8.0),
          ),
          decoration: BoxDecoration(
            color: isSelected ? AppTheme.primaryPurple.withOpacity(0.18) : Colors.transparent,
            borderRadius: BorderRadius.circular(20),
            border: isSelected
                ? Border.all(
                    color: AppTheme.primaryPurple.withOpacity(0.4),
                    width: borderWidth,
                  )
                : null,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  Icon(
                    icon,
                    size: (isCenter ? adapt.dp(22) : adapt.dp(20)).clamp(17.0, 26.0),
                    color: isSelected ? activeText : colors.textMuted,
                  ),
                  if (badge != null)
                    Positioned(
                      top: -6,
                      right: -10,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                        decoration: BoxDecoration(
                          color: isVip ? AppTheme.primaryPurple : const Color(0xFF18181B),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: AppTheme.primaryPurple.withOpacity(0.5),
                            width: borderWidth,
                          ),
                        ),
                        child: Text(
                          badge,
                          style: const TextStyle(
                            fontSize: 8,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              SizedBox(height: adapt.dp(3).clamp(2.0, 5.0)),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: adapt.dp(9).clamp(8.5, 11.0),
                  fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                  color: isSelected ? activeText : colors.textMuted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
