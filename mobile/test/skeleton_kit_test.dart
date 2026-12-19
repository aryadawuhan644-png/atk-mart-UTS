import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:atkmart_mobile/widgets/skeleton.dart';
import 'package:atkmart_mobile/widgets/state_views.dart';

Widget _wrap(Widget child, {bool disableAnimations = false}) {
  return MediaQuery(
    data: MediaQueryData(disableAnimations: disableAnimations),
    child: MaterialApp(home: Scaffold(body: child)),
  );
}

void main() {
  testWidgets('skeleton komposit dirender tanpa error', (tester) async {
    await tester.pumpWidget(_wrap(const SingleChildScrollView(
      child: Column(children: [
        BannerSkeleton(),
        SpotlightSkeleton(),
        ProductGridSkeleton(),
        ProductDetailSkeleton(),
        LoadMoreSkeleton(),
      ]),
    )));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(SkeletonBox), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('satu ShimmerScope = satu ticker walau banyak kotak',
      (tester) async {
    await tester.pumpWidget(_wrap(const ShimmerScope(
      child: Column(children: [
        SkeletonBox(height: 10),
        SkeletonBox(height: 10),
        SkeletonBox(height: 10),
      ]),
    )));
    await tester.pump(const Duration(milliseconds: 200));
    expect(tester.binding.transientCallbackCount, 1);
  });

  testWidgets('animasi dimatikan: tidak ada ticker berjalan', (tester) async {
    await tester.pumpWidget(_wrap(
      const ListSkeleton(count: 2),
      disableAnimations: true,
    ));
    await tester.pumpAndSettle();
    expect(tester.binding.transientCallbackCount, 0);
  });

  testWidgets('state kosong dan error menampilkan aksi', (tester) async {
    var retried = false;
    await tester.pumpWidget(_wrap(AppErrorState(
      message: 'Koneksi bermasalah',
      onRetry: () => retried = true,
    )));
    await tester.tap(find.text('Coba lagi'));
    expect(retried, isTrue);

    await tester.pumpWidget(_wrap(const AppEmptyState(title: 'Belum ada data')));
    expect(find.text('Belum ada data'), findsOneWidget);
  });
}
