import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import '../../../api/layanan_api.dart';
import '../../../theme/app_theme.dart';
import '../../../widgets/skeleton.dart';
import '../../../widgets/state_views.dart';

class VoucherHistoryPage extends StatefulWidget {
  const VoucherHistoryPage({super.key});

  @override
  State<VoucherHistoryPage> createState() => _VoucherHistoryPageState();
}

class _VoucherHistoryPageState extends State<VoucherHistoryPage> {
  final _rupiah = NumberFormat.currency(
    locale: 'id_ID',
    symbol: 'Rp ',
    decimalDigits: 0,
  );
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _tersedia = [];
  List<Map<String, dynamic>> _digunakan = [];
  List<Map<String, dynamic>> _kedaluwarsa = [];
  List<Map<String, dynamic>> _dibatalkan = [];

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
      final data = await LayananApi.ambilRiwayatVoucher();
      if (!mounted) return;
      setState(() {
        _tersedia =
            ((data['tersedia'] as List?) ?? []).cast<Map<String, dynamic>>();
        _digunakan =
            ((data['digunakan'] as List?) ?? []).cast<Map<String, dynamic>>();
        _kedaluwarsa =
            ((data['kedaluwarsa'] as List?) ?? []).cast<Map<String, dynamic>>();
        _dibatalkan =
            ((data['dibatalkan'] as List?) ?? []).cast<Map<String, dynamic>>();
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

  Widget _buildAvailableList(
    List<Map<String, dynamic>> items, {
    bool canCopy = true,
  }) {
    if (items.isEmpty) {
      return const AppEmptyState(
        icon: Icons.confirmation_number_outlined,
        title: 'Tidak ada voucher pada kategori ini.',
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
      itemCount: items.length,
      separatorBuilder: (_, _) => const SizedBox(height: 12),
      itemBuilder: (_, i) {
        final v = items[i];
        final kode = v['kode']?.toString() ?? '';
        final nama = v['nama']?.toString() ?? kode;
        final jenis = v['jenis_diskon']?.toString() ?? 'nominal';
        final nilai = (v['nilai_diskon'] as num?)?.toInt() ?? 0;
        final exp = v['tanggal_berakhir']?.toString().split('T').first;
        return Container(
          padding: const EdgeInsets.all(16),
          decoration: AppDecor.tile(),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: canCopy ? AppColors.primary : AppColors.studio,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.local_offer_rounded,
                  size: 20,
                  color: canCopy ? Colors.white : AppColors.textSecondary,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '$kode — $nama',
                      style: const TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      jenis == 'persentase'
                          ? 'Diskon $nilai%'
                          : 'Potongan ${_rupiah.format(nilai)}',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: canCopy
                            ? AppColors.emerald
                            : AppColors.textSecondary,
                      ),
                    ),
                    if (exp != null) ...[
                      const SizedBox(height: 3),
                      Text(
                        'Berlaku s/d: $exp',
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (canCopy)
                IconButton(
                  icon: const Icon(
                    Icons.copy_rounded,
                    size: 19,
                    color: AppColors.primary,
                  ),
                  tooltip: 'Salin Kode',
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: kode));
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Kode $kode disalin')),
                    );
                  },
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildUsageList(List<Map<String, dynamic>> items) {
    if (items.isEmpty) {
      return const AppEmptyState(
        icon: Icons.history_rounded,
        title: 'Belum ada riwayat pada kategori ini.',
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
      itemCount: items.length,
      separatorBuilder: (_, _) => const SizedBox(height: 12),
      itemBuilder: (_, i) {
        final u = items[i];
        final kode = u['kode_voucher']?.toString() ?? '';
        final diskon = (u['nilai_diskon'] as num?)?.toInt() ?? 0;
        final tgl = u['tanggal_digunakan']?.toString().split('T').first ?? '-';
        final pesanan = u['pesanan'] as Map<String, dynamic>?;
        final nomorPesanan = pesanan?['nomor_pesanan']?.toString() ?? '-';
        return Container(
          padding: const EdgeInsets.all(16),
          decoration: AppDecor.tile(),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: const BoxDecoration(
                  color: AppColors.emeraldSoft,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.receipt_long_rounded,
                  size: 20,
                  color: AppColors.emerald,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      kode,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'Diskon: ${_rupiah.format(diskon)}',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: AppColors.emerald,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'Pesanan: $nomorPesanan • Tanggal: $tgl',
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 4,
      child: Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(
          backgroundColor: AppColors.surface,
          title: const Text(
            'Riwayat Voucher',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
          ),
          bottom: const TabBar(
            isScrollable: true,
            labelColor: AppColors.primary,
            unselectedLabelColor: AppColors.textSecondary,
            indicatorColor: AppColors.primary,
            labelStyle: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
            tabs: [
              Tab(text: 'Tersedia'),
              Tab(text: 'Digunakan'),
              Tab(text: 'Kedaluwarsa'),
              Tab(text: 'Dibatalkan'),
            ],
          ),
        ),
        body: _loading
            ? const ListSkeleton(count: 4)
            : _error != null
                ? AppErrorState(message: _error!, onRetry: _load)
                : TabBarView(
                    children: [
                      _buildAvailableList(_tersedia, canCopy: true),
                      _buildUsageList(_digunakan),
                      _buildAvailableList(_kedaluwarsa, canCopy: false),
                      _buildUsageList(_dibatalkan),
                    ],
                  ),
      ),
    );
  }
}
