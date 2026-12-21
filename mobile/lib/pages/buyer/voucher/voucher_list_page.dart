import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import '../../../api/layanan_api.dart';
import '../../../api/models/voucher.dart';
import '../../../core/motion.dart';
import '../../../theme/app_theme.dart';
import '../../../widgets/skeleton.dart';
import '../../../widgets/state_views.dart';

class VoucherListPage extends StatefulWidget {
  const VoucherListPage({super.key});

  @override
  State<VoucherListPage> createState() => _VoucherListPageState();
}

class _VoucherListPageState extends State<VoucherListPage> {
  final _rupiah = NumberFormat.currency(
    locale: 'id_ID',
    symbol: 'Rp ',
    decimalDigits: 0,
  );
  bool _loading = true;
  String? _error;
  List<Voucher> _vouchers = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list = await LayananApi.ambilDaftarVoucher();
      if (!mounted) return;
      setState(() {
        _vouchers = list;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString().replaceFirst('Exception: ', '');
        _loading = false;
      });
    }
  }

  String _formatDiskon(Voucher v) {
    if (v.jenisDiskon == 'persentase') {
      final maks = v.maksimalPotongan != null
          ? ' (Maks ${_rupiah.format(v.maksimalPotongan)})'
          : '';
      return 'Diskon ${v.nilaiDiskon}%$maks';
    }
    return 'Potongan ${_rupiah.format(v.nilaiDiskon)}';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.background,
        title: const Text(
          'Voucher & Kode Promo',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
        ),
      ),
      body: RefreshIndicator(
        color: AppColors.primary,
        onRefresh: _load,
        child: _loading
            ? const ListSkeleton(count: 4)
            : _error != null
                ? AppErrorState(message: _error!, onRetry: _load)
                : _vouchers.isEmpty
                    ? const AppEmptyState(
                        icon: Icons.confirmation_number_outlined,
                        title: 'Belum ada voucher tersedia saat ini.',
                        message:
                            'Nantikan promo spesial alat tulis dan perlengkapan kantor berikutnya.',
                      )
                    : Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 760),
                          child: ListView.separated(
                            padding:
                                const EdgeInsets.fromLTRB(16, 12, 16, 28),
                            itemCount: _vouchers.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: 12),
                            itemBuilder: (context, index) {
                              final v = _vouchers[index];
                              return _PromoTile(
                                voucher: v,
                                discountText: _formatDiskon(v),
                                minPurchaseText:
                                    'Min. pembelian ${_rupiah.format(v.minimumPembelian)}',
                                onCopy: () {
                                  Clipboard.setData(
                                    ClipboardData(text: v.kode),
                                  );
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text('Kode ${v.kode} disalin'),
                                    ),
                                  );
                                },
                              );
                            },
                          ),
                        ),
                      ),
      ),
    );
  }
}

class _PromoTile extends StatelessWidget {
  const _PromoTile({
    required this.voucher,
    required this.discountText,
    required this.minPurchaseText,
    required this.onCopy,
  });

  final Voucher voucher;
  final String discountText;
  final String minPurchaseText;
  final VoidCallback onCopy;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: AppDecor.tile(),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Circular Dark Icon Badge (Reference Image 3 Add Promo)
          Container(
            width: 48,
            height: 48,
            decoration: const BoxDecoration(
              color: AppColors.primary,
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.local_offer_rounded,
              color: Colors.white,
              size: 21,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  voucher.nama,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  discountText,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: AppColors.emerald,
                  ),
                ),
                if (voucher.deskripsi != null &&
                    voucher.deskripsi!.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    voucher.deskripsi!,
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.studio,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        voucher.kode,
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                          color: AppColors.primary,
                          letterSpacing: 0.4,
                        ),
                      ),
                    ),
                    Text(
                      minPurchaseText,
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: AppColors.textSecondary,
                      ),
                    ),
                    if (voucher.tanggalBerakhir != null)
                      Text(
                        '• s/d ${voucher.tanggalBerakhir!.split('T').first}',
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: AppColors.textSecondary,
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          PressableScale(
            enableHaptic: true,
            onPressed: onCopy,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              decoration: BoxDecoration(
                color: AppColors.primarySoft,
                borderRadius: BorderRadius.circular(AppRadius.pill),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.copy_rounded, size: 14, color: AppColors.primary),
                  SizedBox(width: 4),
                  Text(
                    'Salin',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: AppColors.primary,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
