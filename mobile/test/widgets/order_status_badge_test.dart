import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:atkmart_mobile/theme/app_theme.dart';
import 'package:atkmart_mobile/widgets/order_status_badge.dart';

void main() {
  testWidgets('shipped order badge uses the semantic caramel palette', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: buildOrderStatusBadge('dikirim')),
      ),
    );

    final badge = tester.widget<Container>(find.byType(Container).first);
    final decoration = badge.decoration! as BoxDecoration;
    final label = tester.widget<Text>(find.text('DIKIRIM'));

    expect(decoration.color, AppColors.accentEarthSoft);
    expect(label.style!.color, AppColors.accentEarth);
  });

  testWidgets('pending payment badge uses warning colors by default', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: buildPaymentStatusBadge(null)),
      ),
    );

    final badge = tester.widget<Container>(find.byType(Container).first);
    final decoration = badge.decoration! as BoxDecoration;
    final label = tester.widget<Text>(
      find.text('Bayar: MENUNGGU PEMBAYARAN'),
    );

    expect(decoration.color, AppColors.warningSoft);
    expect(label.style!.color, AppColors.warning);
  });
}
