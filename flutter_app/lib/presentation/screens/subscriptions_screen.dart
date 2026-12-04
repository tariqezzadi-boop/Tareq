import 'package:flutter/material.dart';
import '../../core/billing/store_billing_service.dart';
import '../../core/theme/app_theme.dart';
import '../../domain/entities/subscription_entity.dart';

class SubscriptionsScreen extends StatefulWidget {
  final SubscriptionEntity subscription;
  final bool isArabic;
  final Future<StoreBillingResult> Function() onSubscribe;
  final Future<StoreBillingResult> Function() onRestore;

  const SubscriptionsScreen({
    super.key,
    required this.subscription,
    required this.isArabic,
    required this.onSubscribe,
    required this.onRestore,
  });

  @override
  State<SubscriptionsScreen> createState() => _SubscriptionsScreenState();
}

class _SubscriptionsScreenState extends State<SubscriptionsScreen>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  bool _busy = false;
  String? _statusMessage;

  Future<void> _handleSubscribeTap() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _statusMessage = null;
    });

    final result = await widget.onSubscribe();
    if (!mounted) return;

    setState(() {
      _busy = false;
      if (!result.initiated) {
        if (result.code == 'product_not_found') {
          _statusMessage = widget.isArabic
              ? 'المنتج (${StoreBillingService.vipProductId}) سيصبح مفعلاً فور ربطه في Google Play Console / App Store Connect.'
              : 'Product (${StoreBillingService.vipProductId}) activates once published in Play Console / App Store Connect.';
        } else {
          _statusMessage = widget.isArabic
              ? 'متجر الفوترة غير متاح حالياً على هذا الجهاز.'
              : 'Store billing is currently unavailable on this device.';
        }
      }
    });
  }

  Future<void> _handleRestoreTap() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _statusMessage = null;
    });

    final result = await widget.onRestore();
    if (!mounted) return;

    setState(() {
      _busy = false;
      _statusMessage = result.initiated
          ? (widget.isArabic
              ? 'تم فحص سجل المشتريات عبر المتجر.'
              : 'Checked previous store purchases.')
          : (widget.isArabic
              ? 'تعذر الاتصال بالمتجر لاستعادة الاشتراك.'
              : 'Could not reach the store to restore purchases.');
    });
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final colors = AppColors.of(context);
    final isAr = widget.isArabic;

    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 128),
        children: [
          Text(
            isAr ? 'اشتراكات Viorik' : 'MEMBERSHIP TIERS',
            style: TextStyle(
              fontSize: 10,
              letterSpacing: 2,
              color: colors.accent,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'VIORIK VIP PASS',
            style: TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.w900,
              color: colors.textPrimary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            isAr
                ? 'اشتراك فخم بـ 2\$ فقط للشهر (عبر متجر Google Play / App Store)'
                : 'Store-verified VIP membership for \$2.00 / month',
            style: TextStyle(fontSize: 12, color: colors.textMuted),
          ),
          const SizedBox(height: 20),

          // VIP Card
          Container(
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: colors.isDark
                    ? const [Color(0xFF1E0E38), Color(0xFF0C0817), Colors.black]
                    : const [Color(0xFFEFE8FC), Colors.white, Color(0xFFF6F2FD)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: AppTheme.primaryPurple.withOpacity(0.4)),
              boxShadow: [
                BoxShadow(
                  color: AppTheme.deepPurple.withOpacity(colors.isDark ? 0.22 : 0.12),
                  blurRadius: 14,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'VIORIK PASS',
                      style: TextStyle(fontSize: 10, letterSpacing: 2, color: colors.accent),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: widget.subscription.isVip
                            ? AppTheme.primaryPurple
                            : colors.surfaceLight,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: colors.border),
                      ),
                      child: Text(
                        widget.subscription.isVip
                            ? (isAr ? 'VIP مفعل' : 'ACTIVE VIP')
                            : (isAr ? 'مجاني' : 'FREE TIER'),
                        style: TextStyle(
                          fontSize: 9,
                          fontWeight: FontWeight.bold,
                          color: widget.subscription.isVip ? Colors.white : colors.textPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 24),
                Text(
                  widget.subscription.memberId,
                  style: TextStyle(
                    fontFamily: 'monospace',
                    letterSpacing: 2,
                    fontSize: 13,
                    color: colors.textSecondary,
                  ),
                ),
                const SizedBox(height: 24),
                ValueListenableBuilder<String>(
                  valueListenable: StoreBillingService.instance.localizedPriceNotifier,
                  builder: (context, livePrice, _) {
                    return Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              isAr ? 'سعر الاشتراك' : 'MONTHLY DUES',
                              style: TextStyle(fontSize: 9, color: colors.textMuted),
                            ),
                            Text(
                              '$livePrice / ${isAr ? 'شهر' : 'mo'}',
                              style: TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.bold,
                                color: colors.textPrimary,
                              ),
                            ),
                          ],
                        ),
                        ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppTheme.primaryPurple,
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                          ),
                          onPressed: _busy || widget.subscription.isVip
                              ? null
                              : _handleSubscribeTap,
                          child: _busy
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : Text(
                                  widget.subscription.isVip
                                      ? (isAr ? 'مفعّل ✓' : 'Active ✓')
                                      : (isAr ? 'اشترك بـ \$2' : 'Subscribe $livePrice'),
                                  style: const TextStyle(fontWeight: FontWeight.bold),
                                ),
                        ),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 14),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton.icon(
                      onPressed: _busy ? null : _handleRestoreTap,
                      icon: Icon(Icons.restore_rounded, size: 16, color: colors.accent),
                      label: Text(
                        isAr ? 'استعادة المشتريات' : 'Restore Purchases',
                        style: TextStyle(fontSize: 11, color: colors.accent),
                      ),
                    ),
                  ],
                ),
                if (_statusMessage != null) ...[
                  const SizedBox(height: 8),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: colors.surfaceLight,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: colors.border),
                    ),
                    child: Text(
                      _statusMessage!,
                      style: TextStyle(fontSize: 11, color: colors.textSecondary, height: 1.4),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 14),
          Text(
            isAr
                ? 'يتم الدفع وتجديد الاشتراك تلقائياً عبر Google Play أو App Store ويمكن الإلغاء في أي وقت من إعدادات الحساب. راجع سياسة الخصوصية وشروط الاستخدام داخل الإعدادات.'
                : 'Managed and renewed via Google Play / Apple App Store. Cancel anytime in store account settings. Privacy Policy & Terms are available in Settings.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 10.5, color: colors.textMuted, height: 1.5),
          ),
        ],
      ),
    );
  }
}
