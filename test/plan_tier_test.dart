import 'package:azzamah/models/template_model.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('no free tier is offered or requested', () {
    expect(kPaidPlanTiers.contains('free'), isFalse);
    expect(paidTierAtLeast(null), 'standard');
    expect(paidTierAtLeast('free'), 'standard');
    expect(paidTierAtLeast('standard'), 'standard');
    expect(paidTierAtLeast('plus'), 'plus');
    expect(paidTierAtLeast('professional'), 'professional');
  });

  test('awaiting payment = pending and not yet given a plan', () {
    expect(invitationAwaitingPayment({'payment_status': 'pending', 'plan_tier': 'free'}), isTrue);
    expect(invitationAwaitingPayment({'payment_status': 'pending', 'plan_tier': 'plus'}), isFalse);
    expect(invitationAwaitingPayment({'payment_status': 'active', 'plan_tier': 'free'}), isFalse);
  });
}
