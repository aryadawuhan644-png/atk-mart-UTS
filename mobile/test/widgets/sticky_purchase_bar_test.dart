import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:atkmart_mobile/pages/buyer/catalog/product_detail_widgets.dart';

void main() {
  testWidgets('quantity controls meet the 48dp touch target', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          bottomNavigationBar: StickyPurchaseBar(
            quantity: 1,
            subtotalText: 'Rp 5.000',
            canOrder: true,
            isPreOrder: false,
            canDecrease: false,
            canIncrease: true,
            isAddingToCart: false,
            isBuyingNow: false,
            onDecrease: () {},
            onIncrease: () {},
            onAddToCart: () {},
            onBuyNow: () {},
          ),
        ),
      ),
    );

    final controls = find.byType(IconButton);
    expect(controls, findsNWidgets(2));
    for (final control in controls.evaluate()) {
      expect(tester.getSize(find.byWidget(control.widget)).shortestSide, 48);
    }
  });
}
