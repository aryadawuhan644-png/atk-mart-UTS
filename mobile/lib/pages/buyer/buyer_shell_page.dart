import 'package:flutter/material.dart';
import '../../core/motion.dart';
import '../../widgets/floating_pill_nav.dart';
import 'catalog/catalog_page.dart';
import 'orders/pesanan_saya_page.dart';
import 'orders/riwayat_pesanan_page.dart';
import 'profile/profil_pembeli_page.dart';

class PembeliShellPage extends StatefulWidget {
  const PembeliShellPage({super.key});

  @override
  State<PembeliShellPage> createState() => _PembeliShellPageState();
}

class _PembeliShellPageState extends State<PembeliShellPage> {
  int _currentIndex = 0;
  final Set<int> _visited = {0};
  final GlobalKey<ProdukListPageState> _katalogKey = GlobalKey<ProdukListPageState>();
  final GlobalKey<PesananSayaPageState> _pesananKey = GlobalKey<PesananSayaPageState>();
  final GlobalKey<RiwayatPesananPageState> _riwayatKey = GlobalKey<RiwayatPesananPageState>();

  @override
  void initState() {
    super.initState();
    // Cegah double fetch saat login; hanya refresh jika belum diinisialisasi
    if (StateKeranjang.countNotifier.value == 0) {
      StateKeranjang.refresh();
    }
  }

  void _onDestinationSelected(int index) {
    if (index == _currentIndex) {
      switch (index) {
        case 0:
          _katalogKey.currentState?.handleReload();
          break;
        case 1:
          _pesananKey.currentState?.reload();
          break;
        case 2:
          _riwayatKey.currentState?.reload();
          break;
        case 3:
          setState(() {});
          break;
      }
      return;
    }
    setState(() {
      _currentIndex = index;
      _visited.add(index);
    });
  }

  Widget _buildTab(int index) {
    if (!_visited.contains(index)) return const SizedBox.shrink();
    switch (index) {
      case 0:
        return ProdukListPage(key: _katalogKey);
      case 1:
        return PesananSayaPage(key: _pesananKey, embedded: true);
      case 2:
        return RiwayatPesananPage(key: _riwayatKey, embedded: true);
      case 3:
        return const ProfilPembeliPage();
      default:
        return const SizedBox.shrink();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _currentIndex,
        children: List.generate(4, _buildTab),
      ),
      bottomNavigationBar: FloatingPillNav(
        currentIndex: _currentIndex,
        onSelected: _onDestinationSelected,
        items: _navItems,
      ),
    );
  }
}

const List<PillNavItem> _navItems = [
  PillNavItem(
    label: 'Katalog',
    icon: Icons.storefront_outlined,
    selectedIcon: Icons.storefront_rounded,
  ),
  PillNavItem(
    label: 'Pesanan',
    icon: Icons.local_shipping_outlined,
    selectedIcon: Icons.local_shipping_rounded,
  ),
  PillNavItem(
    label: 'Riwayat',
    icon: Icons.history_rounded,
    selectedIcon: Icons.history_rounded,
  ),
  PillNavItem(
    label: 'Profil',
    icon: Icons.person_outline_rounded,
    selectedIcon: Icons.person_rounded,
  ),
];

