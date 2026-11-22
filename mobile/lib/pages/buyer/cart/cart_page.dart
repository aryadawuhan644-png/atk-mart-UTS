// lib/pages/buyer/cart/cart_page.dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../api/layanan_api.dart';
import '../../../api/models/cart_item.dart';
import '../../../core/motion.dart';
import '../../../main.dart' show formatAppErrorMessage, SessionPengguna;
import '../../../providers/cart_provider.dart';
import '../checkout/checkout_page.dart';

String _formatRupiah(int nominal) {
  final str = nominal.toString();
  final reg = RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))');
  return 'Rp ${str.replaceAllMapped(reg, (Match m) => '${m[1]}.')}';
}

class KeranjangPage extends ConsumerStatefulWidget {
  final bool embedded;
  const KeranjangPage({super.key, this.embedded = false});

  @override
  ConsumerState<KeranjangPage> createState() => _KeranjangPageState();
}

class _KeranjangPageState extends ConsumerState<KeranjangPage> {
  Set<int>? _selectedItemIds;
  int? _appliedLastAddedProdukId;

  @override
  void initState() {
    super.initState();
    Future.microtask(() => ref.read(cartProvider.notifier).loadKeranjang());
  }

  void _reload() {
    ref.read(cartProvider.notifier).loadKeranjang();
  }

  List<CartItem> _susunItems(List<CartItem> items) {
    final lastAdded = StateKeranjang.lastAddedProdukId;
    if (lastAdded == null) return items;
    final sorted = List<CartItem>.from(items);
    sorted.sort((a, b) {
      final aBaru = a.produkId == lastAdded;
      final bBaru = b.produkId == lastAdded;
      if (aBaru == bBaru) return a.id.compareTo(b.id);
      return aBaru ? -1 : 1;
    });
    return sorted;
  }

  String _formatErrorMessage(Object error) => formatAppErrorMessage(error);

  Future<void> _updateItemQty(CartItem item, int newQty) async {
    final isProcessing = ref.read(cartProvider).isProcessing;
    if (isProcessing) return;
    if (newQty <= 0) {
      if (await _confirmDeleteItem(item)) _reload();
      return;
    }
    try {
      await ref.read(cartProvider.notifier).updateJumlah(item.id, newQty, item.jumlah);
    } on ConflictException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(formatAppErrorMessage(e)), backgroundColor: const Color(0xFFB91C1C), behavior: SnackBarBehavior.floating));
    } on ValidationException catch (e) {
      if (!mounted) return;
      final msg = e.errors.values.expand((i) => i is List ? i : [i]).join(', ');
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg.isNotEmpty ? msg : formatAppErrorMessage(e)), backgroundColor: const Color(0xFFB91C1C), behavior: SnackBarBehavior.floating));
    } on RequestTimeoutException {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Permintaan ubah kuantitas timeout. Coba lagi.'), backgroundColor: Color(0xFFB91C1C), behavior: SnackBarBehavior.floating));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(formatAppErrorMessage(e)), backgroundColor: const Color(0xFFB91C1C), behavior: SnackBarBehavior.floating));
    }
  }

  Future<bool> _confirmDeleteItem(CartItem item) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hapus Produk'),
        content: Text('Hapus "${item.nama}" dari keranjang belanja?', style: const TextStyle(fontSize: 14)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Batal')),
          ElevatedButton(style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFB91C1C), foregroundColor: Colors.white),
              onPressed: () => Navigator.pop(ctx, true), child: const Text('Hapus')),
        ],
      ),
    );
    if (confirmed != true) return false;
    try {
      await ref.read(cartProvider.notifier).hapusItem(item.id);
      if (!mounted) return true;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('"${item.nama}" telah dihapus dari keranjang.'), backgroundColor: const Color(0xFF16754B), behavior: SnackBarBehavior.floating));
      return true;
    } on RequestTimeoutException {
      if (!mounted) return false;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Permintaan hapus produk timeout. Coba lagi.'), backgroundColor: Color(0xFFB91C1C), behavior: SnackBarBehavior.floating));
      return false;
    } catch (e) {
      if (!mounted) return false;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(formatAppErrorMessage(e)), backgroundColor: const Color(0xFFB91C1C), behavior: SnackBarBehavior.floating));
      return false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final isProcessing =
        ref.watch(cartProvider.select((c) => c.isProcessing));

    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: !widget.embedded,
        title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Keranjang Belanja', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          if (SessionPengguna.currentAccount != null)
            Text('Akun: ${SessionPengguna.currentAccount!.nama}', style: const TextStyle(fontSize: 11, color: Color(0xFF6B7280))),
        ]),
        actions: [
          IconButton(icon: const Icon(Icons.refresh), tooltip: 'Segarkan', onPressed: isProcessing ? null : _reload),
        ],
      ),
      body: Consumer(
        builder: (context, ref, _) {
          final cartState = ref.watch(cartProvider);
          if (cartState.isLoading && cartState.data == null) {
            return const Center(child: CircularProgressIndicator());
          }
          if (cartState.error != null && cartState.data == null) {
            return Center(child: Padding(padding: const EdgeInsets.all(24.0), child: Column(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.error_outline, size: 48, color: Color(0xFFB91C1C)),
              const SizedBox(height: 12),
              Text(_formatErrorMessage(cartState.error!), textAlign: TextAlign.center, style: const TextStyle(fontSize: 14, color: Color(0xFF172033))),
              const SizedBox(height: 16),
              ElevatedButton.icon(style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0B2342), foregroundColor: Colors.white),
                  icon: const Icon(Icons.refresh), label: const Text('Coba Lagi'), onPressed: _reload),
            ])));
          }

          final cartData = cartState.data;
          final items = _susunItems(cartData?.items ?? []);
          if (items.isEmpty) {
            return Center(child: Padding(padding: const EdgeInsets.all(24.0), child: Column(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.shopping_cart_outlined, size: 64, color: Color(0xFF94A3B8)),
              const SizedBox(height: 12),
              const Text('Keranjang belanja Anda masih kosong.', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Color(0xFF172033))),
              const SizedBox(height: 6),
              const Text('Pilih perlengkapan kantor atau alat tulis impian Anda sekarang.', textAlign: TextAlign.center, style: TextStyle(fontSize: 13, color: Color(0xFF6B7280))),
              const SizedBox(height: 18),
              ElevatedButton.icon(style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0B2342), foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12)),
                  icon: const Icon(Icons.storefront_outlined), label: const Text('Mulai Belanja'), onPressed: () => Navigator.pop(context)),
            ])));
          }

          final itemIds = items.map((e) => e.id).toSet();
          final lastAdded = StateKeranjang.lastAddedProdukId;
          if (_selectedItemIds == null || lastAdded != _appliedLastAddedProdukId) {
            _selectedItemIds = lastAdded == null ? <int>{} : items.where((i) => i.produkId == lastAdded).map((i) => i.id).toSet();
            _appliedLastAddedProdukId = lastAdded;
          } else {
            _selectedItemIds = _selectedItemIds!.intersection(itemIds);
          }

          final selectedItems = items.where((i) => _selectedItemIds!.contains(i.id)).toList();
          final int selectedSubtotal = selectedItems.fold(0, (sum, i) => sum + i.subtotal);
          final bool isAllSelected = items.isNotEmpty && _selectedItemIds!.length == items.length;
          final bool canCheckout = !isProcessing && selectedItems.isNotEmpty;

          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 860),
              child: Column(children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              decoration: const BoxDecoration(color: Colors.white, border: Border(bottom: BorderSide(color: Color(0xFFE5E7EB), width: 0.8))),
              child: Row(children: [
                Checkbox(
                  value: isAllSelected,
                  activeColor: const Color(0xFF0B2342),
                  tristate: _selectedItemIds!.isNotEmpty && !isAllSelected,
                  onChanged: isProcessing ? null : (val) {
                    setState(() {
                      if (val == true) { _selectedItemIds = Set.from(itemIds); }
                      else { _selectedItemIds = <int>{}; }
                    });
                  },
                ),
                Text('Pilih Semua (${_selectedItemIds!.length}/${items.length})',
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Color(0xFF172033))),
              ]),
            ),
            Expanded(child: ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: items.length,
              separatorBuilder: (_, _) => const SizedBox(height: 10),
              itemBuilder: (context, index) {
                final item = items[index];
                final isChecked = _selectedItemIds!.contains(item.id);
                return Dismissible(
                  key: ValueKey(item.produkId),
                  direction: isProcessing ? DismissDirection.none : DismissDirection.endToStart,
                  confirmDismiss: (_) => _confirmDeleteItem(item),
                  onDismissed: (_) => _reload(),
                  background: const SizedBox.shrink(),
                  secondaryBackground: Container(
                    alignment: Alignment.centerRight, padding: const EdgeInsets.symmetric(horizontal: 20),
                    decoration: BoxDecoration(color: const Color(0xFFB91C1C), borderRadius: BorderRadius.circular(12)),
                    child: const Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(Icons.delete_outline, color: Colors.white), SizedBox(width: 8),
                      Text('Hapus', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
                    ]),
                  ),
                  child: Container(
                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: isChecked ? const Color(0xFF0B2342) : const Color(0xFFE5E7EB), width: isChecked ? 1.5 : 1)),
                    child: Padding(padding: const EdgeInsets.all(14), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Checkbox(
                          value: isChecked, activeColor: const Color(0xFF0B2342),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
                          onChanged: isProcessing ? null : (val) {
                            setState(() {
                              if (val == true) { _selectedItemIds!.add(item.id); }
                              else { _selectedItemIds!.remove(item.id); }
                            });
                          },
                        ),
                        const SizedBox(width: 6),
                        Container(
                          width: 40,
                          height: 40,
                          margin: const EdgeInsets.only(right: 8),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF3F4F6),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(
                            Icons.inventory_2_outlined,
                            size: 20,
                            color: Color(0xFF0B2342),
                          ),
                        ),
                        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(item.nama, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: Color(0xFF172033))),
                          const SizedBox(height: 4),
                          Text('Harga satuan: ${_formatRupiah(item.hargaSatuan)}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: Color(0xFF6B7280))),
                        ])),
                        IconButton(
                          icon: const Icon(Icons.delete_outline, size: 20, color: Color(0xFFDC2626)),
                          tooltip: 'Hapus item', padding: EdgeInsets.zero,
                          onPressed: isProcessing ? null : () async { if (await _confirmDeleteItem(item)) _reload(); },
                        ),
                      ]),
                      const Divider(height: 16, color: Color(0xFFF7F8FA)),
                      Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                        Container(
                          decoration: BoxDecoration(color: const Color(0xFFF7F8FA), borderRadius: BorderRadius.circular(8), border: Border.all(color: const Color(0xFFE5E7EB))),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            IconButton(
                              icon: Icon(item.jumlah <= 1 ? Icons.delete_outline : Icons.remove, size: 16, color: item.jumlah <= 1 ? const Color(0xFFB91C1C) : const Color(0xFF172033)),
                              padding: EdgeInsets.zero, constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                              onPressed: isProcessing ? null : () => _updateItemQty(item, item.jumlah - 1),
                            ),
                            Container(constraints: const BoxConstraints(minWidth: 32), alignment: Alignment.center,
                                child: Text('${item.jumlah}', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Color(0xFF172033)))),
                            IconButton(
                              icon: const Icon(Icons.add, size: 16, color: Color(0xFF172033)),
                              padding: EdgeInsets.zero, constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                              onPressed: isProcessing ? null : () => _updateItemQty(item, item.jumlah + 1),
                            ),
                          ]),
                        ),
                        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                          const Text('Subtotal', style: TextStyle(fontSize: 11, color: Color(0xFF6B7280))),
                          Text(_formatRupiah(item.subtotal), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Color(0xFF172033))),
                        ]),
                      ]),
                    ])),
                  ),
                );
              },
            )),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(color: Colors.white, boxShadow: [BoxShadow(color: const Color(0xFF172033).withValues(alpha: 0.06), blurRadius: 10, offset: const Offset(0, -3))]),
              child: SafeArea(top: false, child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Subtotal (${selectedItems.length} terpilih)', style: const TextStyle(fontSize: 12, color: Color(0xFF6B7280))),
                  Text(_formatRupiah(selectedSubtotal), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Color(0xFF0B2342))),
                ]),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: canCheckout ? const Color(0xFF0B2342) : const Color(0xFF94A3B8),
                    foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  icon: const Icon(Icons.arrow_forward, size: 18),
                  label: Text('Checkout (${selectedItems.length})', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
                  onPressed: canCheckout ? () async {
                    await Navigator.push(context, MaterialPageRoute(builder: (_) => CheckoutPage(selectedItemIds: _selectedItemIds!.toList())));
                    _reload();
                  } : null,
                ),
              ])),
            ),
          ])),
        );
      },
    ),
    );
  }
}
