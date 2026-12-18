import 'package:atkmart_mobile/widgets/floating_pill_nav.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _items = [
  PillNavItem(label: 'Katalog', icon: Icons.storefront_outlined, selectedIcon: Icons.storefront_rounded),
  PillNavItem(label: 'Pesanan', icon: Icons.local_shipping_outlined, selectedIcon: Icons.local_shipping_rounded),
  PillNavItem(label: 'Profil', icon: Icons.person_outline_rounded, selectedIcon: Icons.person_rounded),
];

Widget _host(int index, ValueChanged<int> onSelected, {bool reduce = false}) {
  return MediaQuery(
    data: MediaQueryData(disableAnimations: reduce),
    child: MaterialApp(
      home: Scaffold(
        bottomNavigationBar: FloatingPillNav(
          items: _items,
          currentIndex: index,
          onSelected: onSelected,
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('hanya item terpilih yang menampilkan label', (tester) async {
    await tester.pumpWidget(_host(0, (_) {}));
    await tester.pumpAndSettle();
    expect(find.text('Katalog'), findsOneWidget);
    expect(find.text('Pesanan'), findsNothing);
    expect(find.text('Profil'), findsNothing);
  });

  testWidgets('tap memanggil onSelected dengan indeks benar', (tester) async {
    int? tapped;
    await tester.pumpWidget(_host(0, (i) => tapped = i));
    await tester.tap(find.byIcon(Icons.local_shipping_outlined));
    expect(tapped, 1);
  });

  testWidgets('semantik: tombol, selected, dan target sentuh >= 48dp', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(_host(1, (_) {}));
    await tester.pumpAndSettle();
    expect(
      tester.getSemantics(find.bySemanticsLabel('Pesanan')),
      matchesSemantics(label: 'Pesanan', isButton: true, isSelected: true, hasSelectedState: true, hasTapAction: true, hasEnabledState: false),
    );
    for (final icon in [Icons.storefront_outlined, Icons.person_outline_rounded]) {
      final size = tester.getSize(find.ancestor(of: find.byIcon(icon), matching: find.byType(AnimatedContainer)).first);
      expect(size.width >= 48 && size.height >= 48, isTrue);
    }
    handle.dispose();
  });

  testWidgets('animasi dimatikan: selesai tanpa frame tertunda', (tester) async {
    await tester.pumpWidget(_host(0, (_) {}, reduce: true));
    await tester.pump();
    expect(tester.binding.transientCallbackCount, 0);
  });
}
