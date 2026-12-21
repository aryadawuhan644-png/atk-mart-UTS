import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:atkmart_mobile/widgets/wishlist_heart_button.dart';

void main() {
  testWidgets('wishlist heart has a 48dp touch target', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: WishlistHeartButton(
            isWishlisted: false,
            onTap: () {},
          ),
        ),
      ),
    );

    final gesture = find.byType(GestureDetector);
    expect(tester.getSize(gesture).shortestSide, 48);
  });
}
