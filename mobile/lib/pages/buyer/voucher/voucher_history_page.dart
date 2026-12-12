import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import '../../../api/layanan_api.dart';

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
        _tersedia = ((data['tersedia'] as List?) ?? []).cast<Map<String, dynamic>>();
        _digunakan = ((data['digunakan'] as List?) ?? []).cast<Map<String, dynamic>>();
        _kedaluwarsa = ((data['kedaluwarsa'] as List?) ?? []).cast<Map<String, dynamic>>();
        _dibatalkan = ((data['dibatalkan'] as List?) ?? []).cast<Map<String, dynamic>>();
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

  Widget _buildAvailableList(List<Map<String, dynamic>> items, {bool canCopy = true}) {
    if (items.isEmpty) {
      return const Center(child: Text('Tidak ada voucher pada kategori ini.'));
    }
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: items.length,
      separatorBuilder: (_, _) => const SizedBox(height: 12),
      itemBuilder: (_, i) {
        final v = items[i];
        final kode = v['kode']?.toString() ?? '';
        final nama = v['nama']?.toString() ?? kode;
        final jenis = v['jenis_diskon']?.toString() ?? 'nominal';
        final nilai = (v['nilai_diskon'] as num?)?.toInt() ?? 0;
        final exp = v['tanggal_berakhir']?.toString().split('T').first;
        return Card(
          child: ListTile(
            title: Text('$kode — $nama', style: const TextStyle(fontWeight: FontWeight.w600)),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(jenis == 'persentase' ? 'Diskon $nilai%' : 'Potongan ${_rupiah.format(nilai)}'),
                if (exp != null) Text('Berlaku s/d: $exp', style: const TextStyle(fontSize: 12)),
              ],
            ),
            trailing: canCopy
                ? IconButton(
                    icon: const Icon(Icons.copy),
                    tooltip: 'Salin Kode',
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: kode));
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('Kode $kode disalin')),
                      );
                    },
                  )
                : null,
          ),
        );
      },
    );
  }

  Widget _buildUsageList(List<Map<String, dynamic>> items) {
    if (items.isEmpty) {
      return const Center(child: Text('Belum ada riwayat pada kategori ini.'));
    }
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: items.length,
      separatorBuilder: (_, _) => const SizedBox(height: 12),
      itemBuilder: (_, i) {
        final u = items[i];
        final kode = u['kode_voucher']?.toString() ?? '';
        final diskon = (u['nilai_diskon'] as num?)?.toInt() ?? 0;
        final tgl = u['tanggal_digunakan']?.toString().split('T').first ?? '-';
        final pesanan = u['pesanan'] as Map<String, dynamic>?;
        final nomorPesanan = pesanan?['nomor_pesanan']?.toString() ?? '-';
        return Card(
          child: ListTile(
            title: Text(kode, style: const TextStyle(fontWeight: FontWeight.bold)),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Diskon: ${_rupiah.format(diskon)}'),
                Text('Pesanan: $nomorPesanan • Tanggal: $tgl', style: const TextStyle(fontSize: 12)),
              ],
            ),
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
        appBar: AppBar(
          title: const Text('Riwayat Voucher'),
          bottom: const TabBar(
            isScrollable: true,
            tabs: [
              Tab(text: 'Tersedia'),
              Tab(text: 'Digunakan'),
              Tab(text: 'Kedaluwarsa'),
              Tab(text: 'Dibatalkan'),
            ],
          ),
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(_error!),
                        const SizedBox(height: 8),
                        ElevatedButton(onPressed: _load, child: const Text('Coba Lagi')),
                      ],
                    ),
                  )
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
