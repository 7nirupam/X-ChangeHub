import 'dart:async';
import 'package:razorpay_flutter/razorpay_flutter.dart';
import 'growth.dart';

class SessionCheckout {
  static bool canCharge(Data x, {required bool plan}) =>
      testRelease &&
      plan &&
      x['testCheckout'] == true &&
      x['adminSandbox'] == true;
  static bool _busy = false;
  static String describe(String? state) => switch (state) {
    'active' => 'Premium is already active.',
    'booked' => 'Your seat is confirmed. No payment was required.',
    'sandbox' ||
    'captured' => 'Test payment verified. Your real membership is unchanged.',
    'full' => 'All seats are taken. No payment was started.',
    'review' =>
      'Payment needs review. Keep the reference in Payment history and do not pay again.',
    'pending' ||
    'waiting' => 'Confirmation pending. Check Payment history before retrying.',
    'unavailable' =>
      'Booking unavailable. Refresh to see current prices and availability.',
    _ => 'Could not confirm payment. Check Payment history before retrying.',
  };

  static Future<String> start(Growth h, Data product, int quote) async {
    if (!isPremiumPlan(product) ||
        quote != premiumPaise ||
        h.premium ||
        !canCharge(h.data, plan: true))
      return describe('unavailable');
    if (_busy) return 'A checkout is already in progress.';
    _busy = true;
    final owner = h.owner;
    Razorpay? sdk;
    try {
      final Data order = await h.request('checkout', {
        'product': product['id'],
        'plan': product['days'] != null,
        'quoted': quote,
      });
      if (owner == null || h.closed || h.owner != owner)
        return 'Account changed.';
      if (order['state'] != 'checkout') return describe(order['state']);
      if (order['order'] is! String ||
          !RegExp(r'^order_[a-zA-Z0-9]+$').hasMatch(order['order']) ||
          order['id'] is! String ||
          order['amount'] != quote ||
          !(order['key'] as String).startsWith('rzp_test_') ||
          h.data['testCheckout'] != true)
        return describe('unavailable');
      final done = Completer<PaymentSuccessResponse?>();
      sdk = Razorpay();
      sdk.on(Razorpay.EVENT_PAYMENT_SUCCESS, (PaymentSuccessResponse response) {
        if (!done.isCompleted) done.complete(response);
      });
      sdk.on(Razorpay.EVENT_PAYMENT_ERROR, (PaymentFailureResponse response) {
        if (!done.isCompleted) done.complete(null);
      });
      sdk.on(Razorpay.EVENT_EXTERNAL_WALLET, (ExternalWalletResponse response) {
        if (!done.isCompleted) done.complete(null);
      });
      sdk.open({
        'key': order['key'],
        'order_id': order['order'],
        'amount': quote,
        'currency': 'INR',
        'name': 'XchangeHub · Test',
        'description': product['title'],
        'timeout': 600,
      });
      final success = await done.future.timeout(
        const Duration(minutes: 11),
        onTimeout: () => null,
      );
      if (h.closed || h.owner != owner)
        return 'Account changed. Sign in again to check Payment history.';
      if (success == null || success.orderId != order['order'])
        return 'Checkout closed. If charged, check Payment history before retrying.';
      final Data result = await h.request('verifyPayment', {
        'id': order['id'],
        'payment': success.paymentId,
        'signature': success.signature,
      });
      return describe(result['state']);
    } on HubError catch (e) {
      return e.message;
    } catch (_) {
      return describe(null);
    } finally {
      sdk?.clear();
      _busy = false;
      if (!h.closed && h.owner == owner) await h.load();
    }
  }
}
