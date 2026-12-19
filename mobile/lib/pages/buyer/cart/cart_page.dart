// lib/pages/buyer/cart/cart_page.dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../api/layanan_api.dart';
import '../../../api/models/cart_item.dart';
import '../../../core/motion.dart';
import '../../../main.dart' show formatAppErrorMessage, SessionPengguna;
import '../../../providers/cart_provider.dart';
import '../../../theme/app_theme.dart';
import '../../../widgets/skeleton.dart';
import '../../../widgets/state_views.dart';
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
      await ref
          .read(cartProvider.notifier)
          .updateJumlah(item.id, newQty, item.jumlah);
    } on ConflictException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(formatAppErrorMessage(e)),
          backgroundColor: AppColors.danger,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } on ValidationException catch (e) {
      if (!mounted) return;
      final msg =
          e.errors.values.expand((i) => i is List ? i : [i]).join(', ');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(msg.isNotEmpty ? msg : formatAppErrorMessage(e)),
          backgroundColor: AppColors.danger,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } on RequestTimeoutException {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Permintaan ubah kuantitas timeout. Coba lagi.'),
          backgroundColor: AppColors.danger,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(formatAppErrorMessage(e)),
          backgroundColor: AppColors.danger,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<bool> _confirmDeleteItem(CartItem item) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hapus Produk'),
        content: Text(
          'Hapus "${item.nama}" dari keranjang belanja?',
          style: const TextStyle(fontSize: 14),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.danger,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (confirmed != true) return false;
    try {
      await ref.read(cartProvider.notifier).hapusItem(item.id);
      if (!mounted) return true;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('"${item.nama}" telah dihapus dari keranjang.'),
          backgroundColor: AppColors.emerald,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return true;
    } on RequestTimeoutException {
      if (!mounted) return false;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Permintaan hapus produk timeout. Coba lagi.'),
          backgroundColor: AppColors.danger,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return false;
    } catch (e) {
      if (!mounted) return false;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(formatAppErrorMessage(e)),
          backgroundColor: AppColors.danger,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final isProcessing =
        ref.watch(cartProvider.select((c) => c.isProcessing));

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        automaticallyImplyLeading: !widget.embedded,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Keranjang Belanja',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
            if (SessionPengguna.currentAccount != null)
              Text(
                'Akun: ${SessionPengguna.currentAccount!.nama}',
                style: const TextStyle(
                  fontSize: 11.5,
                  color: AppColors.textSecondary,
                ),
              ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Segarkan',
            onPressed: isProcessing ? null : _reload,
          ),
        ],
      ),
      body: Consumer(
        builder: (context, ref, _) {
          final cartState = ref.watch(cartProvider);
          if (cartState.isLoading && cartState.data == null) {
            return const ListSkeleton(count: 4);
          }
          if (cartState.error != null && cartState.data == null) {
            return AppErrorState(
              message: _formatErrorMessage(cartState.error!),
              onRetry: _reload,
            );
          }

          final cartData = cartState.data;
          final items = _susunItems(cartData?.items ?? []);
          if (items.isEmpty) {
            return AppEmptyState(
              icon: Icons.shopping_cart_outlined,
              title: 'Keranjang belanja Anda masih kosong.',
              message:
                  'Pilih perlengkapan kantor atau alat tulis impian Anda sekarang.',
              actionLabel: widget.embedded ? null : 'Mulai Belanja',
              onAction: widget.embedded ? null : () => Navigator.pop(context),
            );
          }

          final itemIds = items.map((e) => e.id).toSet();
          final lastAdded = StateKeranjang.lastAddedProdukId;
          if (_selectedItemIds == null ||
              lastAdded != _appliedLastAddedProdukId) {
            _selectedItemIds = lastAdded == null
                ? <int>{}
                : items
                    .where((i) => i.produkId == lastAdded)
                    .map((i) => i.id)
                    .toSet();
            _appliedLastAddedProdukId = lastAdded;
          } else {
            _selectedItemIds = _selectedItemIds!.intersection(itemIds);
          }

          final selectedItems =
              items.where((i) => _selectedItemIds!.contains(i.id)).toList();
          final int selectedSubtotal =
              selectedItems.fold(0, (sum, i) => sum + i.subtotal);
          final bool isAllSelected =
              items.isNotEmpty && _selectedItemIds!.length == items.length;
          final bool canCheckout = !isProcessing && selectedItems.isNotEmpty;

          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 860),
              child: Column(
                children: [
                  // Select-all toolbar
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                    decoration: const BoxDecoration(
                      color: AppColors.surface,
                      border: Border(
                        bottom: BorderSide(color: AppColors.border),
                      ),
                    ),
                    child: Row(
                      children: [
                        Checkbox(
                          value: isAllSelected,
                          activeColor: AppColors.primary,
                          tristate:
                              _selectedItemIds!.isNotEmpty && !isAllSelected,
                          onChanged: isProcessing
                              ? null
                              : (val) {
                                  setState(() {
                                    if (val == true) {
                                      _selectedItemIds = Set.from(itemIds);
                                    } else {
                                      _selectedItemIds = <int>{};
                                    }
                                  });
                                },
                        ),
                        Expanded(
                          child: Text(
                            'Pilih Semua (${_selectedItemIds!.length}/${items.length})',
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              color: AppColors.textPrimary,
                            ),
                          ),
                        ),
                        if (selectedItems.isNotEmpty)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.emeraldSoft,
                              borderRadius:
                                  BorderRadius.circular(AppRadius.pill),
                            ),
                            child: Text(
                              '${selectedItems.length} dipilih',
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: AppColors.emerald,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),

                  // Cart items list
                  Expanded(
                    child: RefreshIndicator(
                      color: AppColors.primary,
                      onRefresh: () async => _reload(),
                      child: ListView.separated(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
                        itemCount: items.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 12),
                        itemBuilder: (context, index) {
                          final item = items[index];
                          final isChecked = _selectedItemIds!.contains(item.id);
                          return Dismissible(
                            key: ValueKey(item.produkId),
                            direction: isProcessing
                                ? DismissDirection.none
                                : DismissDirection.endToStart,
                            confirmDismiss: (_) => _confirmDeleteItem(item),
                            onDismissed: (_) => _reload(),
                            background: const SizedBox.shrink(),
                            secondaryBackground: Container(
                              alignment: Alignment.centerRight,
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 20),
                              decoration: BoxDecoration(
                                color: AppColors.danger,
                                borderRadius:
                                    BorderRadius.circular(AppRadius.md),
                              ),
                              child: const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.delete_outline_rounded,
                                    color: Colors.white,
                                  ),
                                  SizedBox(width: 8),
                                  Text(
                                    'Hapus',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            child: _CartItemCard(
                              item: item,
                              isChecked: isChecked,
                              isProcessing: isProcessing,
                              onToggleChecked: (val) {
                                setState(() {
                                  if (val == true) {
                                    _selectedItemIds!.add(item.id);
                                  } else {
                                    _selectedItemIds!.remove(item.id);
                                  }
                                });
                              },
                              onDecrease: () =>
                                  _updateItemQty(item, item.jumlah - 1),
                              onIncrease: () =>
                                  _updateItemQty(item, item.jumlah + 1),
                              onDelete: () async {
                                if (await _confirmDeleteItem(item)) _reload();
                              },
                            ),
                          );
                        },
                      ),
                    ),
                  ),

                  // Sticky Summary Footer
                  _CartSummaryBar(
                    selectedCount: selectedItems.length,
                    subtotalText: _formatRupiah(selectedSubtotal),
                    canCheckout: canCheckout,
                    onCheckout: () async {
                      await Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => CheckoutPage(
                            selectedItemIds: _selectedItemIds!.toList(),
                          ),
                        ),
                      );
                      _reload();
                    },
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _CartItemCard extends StatelessWidget {
  const _CartItemCard({
    required this.item,
    required this.isChecked,
    required this.isProcessing,
    required this.onToggleChecked,
    required this.onDecrease,
    required this.onIncrease,
    required this.onDelete,
  });

  final CartItem item;
  final bool isChecked;
  final bool isProcessing;
  final ValueChanged<bool?> onToggleChecked;
  final VoidCallback onDecrease;
  final VoidCallback onIncrease;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: MotionConstants.getDuration(context, MotionConstants.fast),
      decoration: AppDecor.tile(
        border: isChecked
            ? Border.all(color: AppColors.primary, width: 1.4)
            : null,
      ),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Checkbox(
                value: isChecked,
                activeColor: AppColors.primary,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(5),
                ),
                onChanged: isProcessing ? null : onToggleChecked,
              ),
              const SizedBox(width: 4),
              Container(
                width: 44,
                height: 44,
                margin: const EdgeInsets.only(right: 10),
                decoration: BoxDecoration(
                  color: AppColors.background,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.inventory_2_outlined,
                  size: 20,
                  color: AppColors.primary,
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.nama,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                        height: 1.25,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Harga satuan: ${_formatRupiah(item.hargaSatuan)}',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                icon: const Icon(
                  Icons.delete_outline_rounded,
                  size: 20,
                  color: AppColors.danger,
                ),
                tooltip: 'Hapus item',
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
                onPressed: isProcessing ? null : onDelete,
              ),
            ],
          ),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 10),
            child: Divider(height: 1, color: AppColors.border),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              // Pill Quantity Stepper (konsisten dengan Detail Produk)
              Container(
                height: 36,
                decoration: BoxDecoration(
                  color: AppColors.background,
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                  border: Border.all(color: AppColors.border),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      icon: Icon(
                        item.jumlah <= 1
                            ? Icons.delete_outline_rounded
                            : Icons.remove_rounded,
                        size: 16,
                        color: item.jumlah <= 1
                            ? AppColors.danger
                            : AppColors.textPrimary,
                      ),
                      padding: EdgeInsets.zero,
                      constraints:
                          const BoxConstraints(minWidth: 34, minHeight: 34),
                      onPressed: isProcessing ? null : onDecrease,
                    ),
                    ConstrainedBox(
                      constraints: const BoxConstraints(minWidth: 30),
                      child: Center(
                        child: Text(
                          '${item.jumlah}',
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(
                        Icons.add_rounded,
                        size: 16,
                        color: AppColors.textPrimary,
                      ),
                      padding: EdgeInsets.zero,
                      constraints:
                          const BoxConstraints(minWidth: 34, minHeight: 34),
                      onPressed: isProcessing ? null : onIncrease,
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  const Text(
                    'Subtotal',
                    style: TextStyle(
                      fontSize: 11,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  Text(
                    _formatRupiah(item.subtotal),
                    style: const TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w800,
                      color: AppColors.primary,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _CartSummaryBar extends StatelessWidget {
  const _CartSummaryBar({
    required this.selectedCount,
    required this.subtotalText,
    required this.canCheckout,
    required this.onCheckout,
  });

  final int selectedCount;
  final String subtotalText;
  final bool canCheckout;
  final VoidCallback onCheckout;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(top: BorderSide(color: AppColors.border)),
        boxShadow: [
          BoxShadow(
            color: Color(0x0D0B2342),
            blurRadius: 12,
            offset: Offset(0, -3),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Subtotal ($selectedCount terpilih)',
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  Text(
                    subtotalText,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: AppColors.primary,
                      letterSpacing: -0.3,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            PressableScale(
              enabled: canCheckout,
              enableHaptic: true,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor:
                      canCheckout ? AppColors.primary : AppColors.border,
                  foregroundColor:
                      canCheckout ? Colors.white : AppColors.textSecondary,
                  elevation: 0,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                  ),
                ),
                icon: const Icon(Icons.arrow_forward_rounded, size: 18),
                label: Text(
                  'Checkout ($selectedCount)',
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                onPressed: canCheckout ? onCheckout : null,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
