import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:in_app_purchase/in_app_purchase.dart';

class StoreBillingResult {
  final bool initiated;
  final String code; // 'ok' | 'store_unavailable' | 'product_not_found' | 'error'

  const StoreBillingResult({
    required this.initiated,
    required this.code,
  });
}

/// Real Google Play Billing (Android) & StoreKit (iOS) manager for the $2 Viorik VIP Pass.
class StoreBillingService {
  StoreBillingService._internal();
  static final StoreBillingService instance = StoreBillingService._internal();

  static const String vipProductId = 'viorik_vip_monthly';

  final InAppPurchase _iap = InAppPurchase.instance;
  StreamSubscription<List<PurchaseDetails>>? _purchaseSub;
  final ValueNotifier<bool> vipActiveNotifier = ValueNotifier<bool>(false);
  final ValueNotifier<String> localizedPriceNotifier = ValueNotifier<String>('\$2.00');
  final ValueNotifier<bool> storeAvailableNotifier = ValueNotifier<bool>(false);

  ProductDetails? _vipProduct;
  bool _initialized = false;
  ValueChanged<bool>? onVipStatusResolved;

  Future<void> init({bool initialVip = false}) async {
    vipActiveNotifier.value = initialVip;
    if (_initialized) return;
    _initialized = true;

    if (kIsWeb) return;

    try {
      _purchaseSub = _iap.purchaseStream.listen(
        _handlePurchaseUpdates,
        onError: (_) {},
      );

      final available = await _iap.isAvailable();
      storeAvailableNotifier.value = available;
      if (!available) return;

      final response = await _iap.queryProductDetails({vipProductId});
      if (response.productDetails.isNotEmpty) {
        _vipProduct = response.productDetails.first;
        localizedPriceNotifier.value = _vipProduct!.price;
      }
    } catch (_) {
      storeAvailableNotifier.value = false;
    }
  }

  Future<void> _handlePurchaseUpdates(List<PurchaseDetails> updates) async {
    for (final purchase in updates) {
      if (purchase.status == PurchaseStatus.purchased ||
          purchase.status == PurchaseStatus.restored) {
        if (purchase.productID == vipProductId) {
          vipActiveNotifier.value = true;
          onVipStatusResolved?.call(true);
        }
      }

      if (purchase.pendingCompletePurchase) {
        try {
          await _iap.completePurchase(purchase);
        } catch (_) {}
      }
    }
  }

  Future<StoreBillingResult> purchaseVip() async {
    if (kIsWeb) {
      return const StoreBillingResult(initiated: false, code: 'store_unavailable');
    }

    try {
      await init(initialVip: vipActiveNotifier.value);
      final available = await _iap.isAvailable();
      storeAvailableNotifier.value = available;
      if (!available) {
        return const StoreBillingResult(initiated: false, code: 'store_unavailable');
      }

      if (_vipProduct == null) {
        final response = await _iap.queryProductDetails({vipProductId});
        if (response.productDetails.isNotEmpty) {
          _vipProduct = response.productDetails.first;
          localizedPriceNotifier.value = _vipProduct!.price;
        }
      }

      final product = _vipProduct;
      if (product == null) {
        return const StoreBillingResult(initiated: false, code: 'product_not_found');
      }

      final param = PurchaseParam(productDetails: product);
      final started = await _iap.buyNonConsumable(purchaseParam: param);
      return StoreBillingResult(
        initiated: started,
        code: started ? 'ok' : 'error',
      );
    } catch (_) {
      return const StoreBillingResult(initiated: false, code: 'error');
    }
  }

  Future<StoreBillingResult> restorePurchases() async {
    if (kIsWeb) {
      return const StoreBillingResult(initiated: false, code: 'store_unavailable');
    }

    try {
      final available = await _iap.isAvailable();
      storeAvailableNotifier.value = available;
      if (!available) {
        return const StoreBillingResult(initiated: false, code: 'store_unavailable');
      }
      await _iap.restorePurchases();
      return const StoreBillingResult(initiated: true, code: 'ok');
    } catch (_) {
      return const StoreBillingResult(initiated: false, code: 'error');
    }
  }

  void dispose() {
    _purchaseSub?.cancel();
    _purchaseSub = null;
  }
}
