// ignore_for_file: use_build_context_synchronously
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import '../../../api/layanan_api.dart';
import '../../../api/models/product.dart';
import '../../../main.dart'
    show
        formatAppErrorMessage,
        ProdukImageWidget,
        produkUpdateNotifier,
        SessionPengguna;
import '../../../widgets/produk_image_widget.dart' show ImageCacheConfig;
import '../../../providers/admin_products_provider.dart';
import '../../../services/product_image_upload_service.dart';

class FormProdukPage extends ConsumerStatefulWidget {
  final Product? produk;
  final ProductImageUploadService? imageUploadService;
  const FormProdukPage({
    this.produk,
    this.imageUploadService,
    super.key,
  });

  @override
  ConsumerState<FormProdukPage> createState() => _FormProdukPageState();
}

class _FormProdukPageState extends ConsumerState<FormProdukPage> {
  final _formKey = GlobalKey<FormState>();

  late final TextEditingController _namaCtrl;
  late final TextEditingController _hargaCtrl;
  late final TextEditingController _stokCtrl;
  late final TextEditingController _beratCtrl;
  late final TextEditingController _deskripsiCtrl;
  late final TextEditingController _estimasiCtrl;

  String _selectedKategori = 'Alat Tulis';
  bool _tersedia = true;
  bool _preOrder = false;

  final List<Map<String, TextEditingController>> _grosirTiers = [];

  XFile? _selectedImageFile;
  Uint8List? _selectedImageBytes;
  PreparedProductImage? _preparedImage;
  bool _isPreparingImage = false;
  late final ProductImageUploadService _imageUploadService;

  bool _gambarDihapus = false;
  Map<String, String> _fieldErrors = {};

  static const List<String> _kategoriOptions = [
    'Alat Tulis',
    'Buku & Perlengkapan Belajar',
  ];

  bool get _isEditMode => widget.produk != null;

  String get _selectedImageSizeLabel {
    if (_preparedImage != null) return _preparedImage!.formattedSize;
    if (_selectedImageBytes == null) return '';
    final bytes = _selectedImageBytes!.lengthInBytes;
    if (bytes >= 1024 * 1024) return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB';
    return '${(bytes / 1024).round()} KB';
  }

  Future<void> _pickImage() async {
    if (_isPreparingImage || ref.read(formProdukLoadingProvider)) return;

    setState(() {
      _isPreparingImage = true;
    });

    try {
      final result = await _imageUploadService.pickFromGallery();
      if (!mounted) return;
      if (result == null) {
        return;
      }

      setState(() {
        _selectedImageFile = result.sourceFile;
        _preparedImage = result.prepared;
        _selectedImageBytes = result.prepared.bytes;
      });
    } on ProductImageException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.message),
          backgroundColor: const Color(0xFFB91C1C),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 5),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Gagal memproses gambar yang dipilih. Silakan pilih gambar lain.'),
          backgroundColor: Color(0xFFB91C1C),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _isPreparingImage = false;
        });
      }
    }
  }

  void _clearSelectedImage() {
    setState(() {
      _selectedImageFile = null;
      _selectedImageBytes = null;
      _preparedImage = null;
    });
  }

  Future<void> _hapusGambarProduk() async {
    if (ref.read(isDeletingGambarProvider) || widget.produk == null) return;

    final konfirmasi = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hapus gambar ini?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Batal')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFB91C1C), foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );

    if (konfirmasi != true || !mounted) return;

    ref.read(isDeletingGambarProvider.notifier).setDeleting(true);

    try {
      await ref
          .read(kelolaProdukProvider.notifier)
          .hapusGambarProduk(widget.produk!.id);
      PaintingBinding.instance.imageCache.clear();
      PaintingBinding.instance.imageCache.clearLiveImages();
      produkUpdateNotifier.value++;
      if (!mounted) return;
      setState(() { _gambarDihapus = true; });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Gambar produk berhasil dihapus.'), backgroundColor: Color(0xFF2E9E5B), behavior: SnackBarBehavior.floating),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(formatAppErrorMessage(e)), backgroundColor: const Color(0xFFB91C1C), behavior: SnackBarBehavior.floating),
      );
    } finally {
      ref.read(isDeletingGambarProvider.notifier).setDeleting(false);
    }
  }

  @override
  void initState() {
    super.initState();
    _imageUploadService = widget.imageUploadService ?? ProductImageUploadService();
    final p = widget.produk;
    _namaCtrl = TextEditingController(text: p?.nama ?? '');
    _hargaCtrl = TextEditingController(text: p != null ? '${p.harga}' : '');
    _stokCtrl = TextEditingController(text: p != null ? '${p.stok}' : '');
    _beratCtrl = TextEditingController(text: p?.berat != null ? '${p!.berat}' : '');
    _deskripsiCtrl = TextEditingController(text: p?.deskripsi ?? '');
    _estimasiCtrl = TextEditingController(text: p?.estimasiTersedia ?? '');

    if (p != null) {
      _selectedKategori = p.kategori;
      _tersedia = p.tersedia;
      _preOrder = p.preOrder;
      for (final tier in p.hargaGrosir) {
        _grosirTiers.add({
          'min': TextEditingController(text: '${tier.minKuantitas}'),
          'harga': TextEditingController(text: '${tier.hargaSatuan}'),
        });
      }
    }
  }

  @override
  void dispose() {
    _namaCtrl.dispose();
    _hargaCtrl.dispose();
    _stokCtrl.dispose();
    _beratCtrl.dispose();
    _deskripsiCtrl.dispose();
    _estimasiCtrl.dispose();
    for (final t in _grosirTiers) {
      t['min']!.dispose();
      t['harga']!.dispose();
    }
    super.dispose();
  }

  void _tambahTierGrosir() {
    setState(() {
      _grosirTiers.add({'min': TextEditingController(), 'harga': TextEditingController()});
    });
  }

  void _hapusTierGrosir(int index) {
    setState(() {
      _grosirTiers[index]['min']!.dispose();
      _grosirTiers[index]['harga']!.dispose();
      _grosirTiers.removeAt(index);
    });
  }

  Future<void> _submit() async {
    if (ref.read(formProdukLoadingProvider) || _isPreparingImage) return;
    if (!_formKey.currentState!.validate()) return;

    for (int i = 0; i < _grosirTiers.length; i++) {
      final minText = _grosirTiers[i]['min']!.text.trim();
      final hargaText = _grosirTiers[i]['harga']!.text.trim();
      if (minText.isEmpty || hargaText.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Tier grosir ke-${i + 1}: min kuantitas dan harga wajib diisi.'), backgroundColor: const Color(0xFFB91C1C), behavior: SnackBarBehavior.floating));
        return;
      }
      final minVal = int.tryParse(minText);
      final hargaVal = int.tryParse(hargaText);
      if (minVal == null || minVal < 2) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Tier grosir ke-${i + 1}: min kuantitas harus angka >= 2.'), backgroundColor: const Color(0xFFB91C1C), behavior: SnackBarBehavior.floating));
        return;
      }
      if (hargaVal == null || hargaVal < 1) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Tier grosir ke-${i + 1}: harga satuan harus angka >= 1.'), backgroundColor: const Color(0xFFB91C1C), behavior: SnackBarBehavior.floating));
        return;
      }
    }

    ref.read(formProdukLoadingProvider.notifier).setLoading(true);
    setState(() {
      _fieldErrors.clear();
    });

    final hargaGrosirPayload = _grosirTiers.map((t) => {
      'min_kuantitas': int.parse(t['min']!.text.trim()),
      'harga_satuan': int.parse(t['harga']!.text.trim()),
    }).toList();

    final payload = <String, dynamic>{
      'nama': _namaCtrl.text.trim(),
      'harga': int.parse(_hargaCtrl.text.trim()),
      'kategori': _selectedKategori,
      'stok': int.parse(_stokCtrl.text.trim()),
      if (_beratCtrl.text.trim().isNotEmpty) 'berat': int.parse(_beratCtrl.text.trim()),
      'tersedia': _tersedia,
      'deskripsi': _deskripsiCtrl.text.trim().isEmpty ? null : _deskripsiCtrl.text.trim(),
      'pre_order': _preOrder,
      'estimasi_tersedia': (!_preOrder || _estimasiCtrl.text.trim().isEmpty) ? null : _estimasiCtrl.text.trim(),
      'harga_grosir': hargaGrosirPayload,
    };

    try {
      final Product savedProduk;
      if (_isEditMode) {
        savedProduk = await ref.read(kelolaProdukProvider.notifier).editProduk(
              id: widget.produk!.id,
              payload: payload,
              gambarFile: _selectedImageFile,
              gambarBytes: _preparedImage?.bytes ?? _selectedImageBytes,
              gambarNama: _preparedImage?.fileName,
            );
      } else {
        savedProduk = await ref.read(kelolaProdukProvider.notifier).tambahProduk(
              payload: payload,
              gambarFile: _selectedImageFile,
              gambarBytes: _preparedImage?.bytes ?? _selectedImageBytes,
              gambarNama: _preparedImage?.fileName,
            );
      }

      if (_selectedImageFile != null || _selectedImageBytes != null) {
        ImageCacheConfig.invalidateProduct(savedProduk.id);
      }
      produkUpdateNotifier.value++;

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_isEditMode ? 'Produk "${payload['nama']}" berhasil diperbarui.' : 'Produk "${payload['nama']}" berhasil ditambahkan.'),
          backgroundColor: const Color(0xFF16754B),
          behavior: SnackBarBehavior.floating,
        ),
      );
      Navigator.pop(context, true);
    } on ValidationException catch (e) {
      if (!mounted) return;
      setState(() {
        _fieldErrors = e.errors.map((key, val) {
          if (val is List && val.isNotEmpty) return MapEntry(key, val.first.toString());
          return MapEntry(key, val.toString());
        });
      });
      final msg = e.errors.values.expand((item) => item is List ? item : [item]).join(', ');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(msg.isNotEmpty ? 'Validasi gagal: $msg' : formatAppErrorMessage(e)), backgroundColor: const Color(0xFFB91C1C), behavior: SnackBarBehavior.floating),
      );
    } on RequestTimeoutException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      final timeoutMsg = _selectedImageBytes != null
          ? 'Upload gambar melebihi batas waktu 30 detik. Periksa koneksi internet lalu coba lagi.'
          : 'Gagal menyimpan produk: ${e.message}';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(timeoutMsg),
          backgroundColor: const Color(0xFFB91C1C),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 6),
          action: SnackBarAction(
            label: 'Coba Lagi',
            textColor: Colors.white,
            onPressed: _submit,
          ),
        ),
      );
    } on NetworkException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(formatAppErrorMessage(e)), backgroundColor: const Color(0xFFB91C1C), behavior: SnackBarBehavior.floating),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(formatAppErrorMessage(e)), backgroundColor: const Color(0xFFB91C1C), behavior: SnackBarBehavior.floating),
      );
    } finally {
      ref.read(formProdukLoadingProvider.notifier).setLoading(false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isSubmitting = ref.watch(formProdukLoadingProvider);

    return Scaffold(
      appBar: AppBar(title: Text(_isEditMode ? 'Edit Produk' : 'Tambah Produk')),
      body: Form(
        key: _formKey,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildImageSection(),
              const SizedBox(height: 16),

              _sectionTitle('Informasi Dasar', Icons.inventory_outlined),
              const SizedBox(height: 10),
              _sectionCard(
                child: Column(
                  children: [
                    TextFormField(
                      controller: _namaCtrl,
                      decoration: InputDecoration(
                        labelText: 'Nama Produk *',
                        hintText: 'Contoh: Pensil 2B Faber-Castell',
                        border: const OutlineInputBorder(),
                        prefixIcon: const Icon(Icons.label_outlined),
                        errorText: _fieldErrors['nama'],
                      ),
                      onChanged: (_) { if (_fieldErrors.containsKey('nama')) setState(() => _fieldErrors.remove('nama')); },
                      validator: (val) {
                        if (val == null || val.trim().isEmpty) return 'Nama produk wajib diisi';
                        if (val.trim().length > 255) return 'Nama produk maksimal 255 karakter';
                        return null;
                      },
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      initialValue: _selectedKategori,
                      decoration: InputDecoration(
                        labelText: 'Kategori *',
                        border: const OutlineInputBorder(),
                        prefixIcon: const Icon(Icons.category_outlined),
                        errorText: _fieldErrors['kategori'],
                      ),
                      items: _kategoriOptions.map((k) => DropdownMenuItem(value: k, child: Text(k))).toList(),
                      onChanged: (val) {
                        if (val != null) setState(() { _selectedKategori = val; _fieldErrors.remove('kategori'); });
                      },
                      validator: (val) => val == null ? 'Kategori wajib dipilih' : null,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _deskripsiCtrl,
                      maxLines: 3,
                      decoration: InputDecoration(
                        labelText: 'Deskripsi (opsional)',
                        hintText: 'Deskripsi singkat produk...',
                        border: const OutlineInputBorder(),
                        prefixIcon: const Icon(Icons.description_outlined),
                        alignLabelWithHint: true,
                        errorText: _fieldErrors['deskripsi'],
                      ),
                      onChanged: (_) { if (_fieldErrors.containsKey('deskripsi')) setState(() => _fieldErrors.remove('deskripsi')); },
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 16),
              _sectionTitle('Harga & Stok', Icons.price_change_outlined),
              const SizedBox(height: 10),
              _sectionCard(
                child: Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _hargaCtrl,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(labelText: 'Harga Normal (Rp) *', hintText: '5000', border: const OutlineInputBorder(), prefixIcon: const Icon(Icons.attach_money), errorText: _fieldErrors['harga']),
                        onChanged: (_) { if (_fieldErrors.containsKey('harga')) setState(() => _fieldErrors.remove('harga')); },
                        validator: (val) {
                          if (val == null || val.trim().isEmpty) return 'Harga wajib diisi';
                          final v = int.tryParse(val.trim());
                          if (v == null || v < 1) return 'Harga harus angka >= 1';
                          return null;
                        },
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextFormField(
                        controller: _stokCtrl,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(labelText: 'Stok (unit) *', hintText: '0', border: const OutlineInputBorder(), prefixIcon: const Icon(Icons.inventory_2_outlined), errorText: _fieldErrors['stok']),
                        onChanged: (_) { if (_fieldErrors.containsKey('stok')) setState(() => _fieldErrors.remove('stok')); },
                        validator: (val) {
                          if (val == null || val.trim().isEmpty) return 'Stok wajib diisi';
                          final v = int.tryParse(val.trim());
                          if (v == null || v < 0) return 'Stok harus angka >= 0';
                          return null;
                        },
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 16),
              _sectionTitle('Status & Ketersediaan', Icons.toggle_on_outlined),
              const SizedBox(height: 10),
              _sectionCard(
                child: Column(
                  children: [
                    SwitchListTile(
                      title: const Text('Produk Tersedia / Aktif', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                      subtitle: Text(_tersedia ? 'Produk ini tampil dan bisa dibeli pelanggan' : 'Produk ini disembunyikan dari pelanggan', style: const TextStyle(fontSize: 12)),
                      value: _tersedia,
                      activeThumbColor: const Color(0xFF0B2342),
                      contentPadding: EdgeInsets.zero,
                      onChanged: (val) => setState(() => _tersedia = val),
                    ),
                    const Divider(height: 8),
                    SwitchListTile(
                      title: const Text('Mode Pre-Order', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                      subtitle: Text(_preOrder ? 'Pelanggan bisa memesan meski stok 0' : 'Hanya bisa dibeli jika stok tersedia', style: const TextStyle(fontSize: 12)),
                      value: _preOrder,
                      activeThumbColor: const Color(0xFFE0A32E),
                      contentPadding: EdgeInsets.zero,
                      onChanged: (val) => setState(() => _preOrder = val),
                    ),
                    if (_preOrder) ...[
                      const SizedBox(height: 10),
                      TextFormField(
                        controller: _estimasiCtrl,
                        decoration: InputDecoration(
                          labelText: 'Estimasi Tanggal Tersedia (opsional)',
                          hintText: 'Contoh: 2026-12-31',
                          helperText: 'Format: YYYY-MM-DD',
                          border: const OutlineInputBorder(),
                          prefixIcon: const Icon(Icons.calendar_today_outlined),
                          errorText: _fieldErrors['estimasi_tersedia'],
                        ),
                        onChanged: (_) { if (_fieldErrors.containsKey('estimasi_tersedia')) setState(() => _fieldErrors.remove('estimasi_tersedia')); },
                        validator: (val) {
                          if (!_preOrder || val == null || val.trim().isEmpty) return null;
                          final dateRegex = RegExp(r'^\d{4}-\d{2}-\d{2}$');
                          if (!dateRegex.hasMatch(val.trim())) return 'Format tanggal tidak valid (YYYY-MM-DD)';
                          return null;
                        },
                      ),
                    ],
                  ],
                ),
              ),

              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(child: _sectionTitle('Harga Grosir (opsional)', Icons.discount_outlined)),
                  TextButton.icon(
                    onPressed: isSubmitting ? null : _tambahTierGrosir,
                    icon: const Icon(Icons.add, size: 16),
                    label: const Text('Tambah Tier'),
                  ),
                ],
              ),
              const SizedBox(height: 10),

              if (_grosirTiers.isEmpty)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(0xFFE5E7EB), width: 0.8)),
                  child: Row(
                    children: [
                      Icon(Icons.info_outline, size: 16, color: Colors.grey.shade500),
                      const SizedBox(width: 8),
                      Text('Belum ada tier grosir.', style: TextStyle(fontSize: 13, color: Colors.grey.shade600)),
                    ],
                  ),
                ),

              ..._grosirTiers.asMap().entries.map((entry) {
                final i = entry.key;
                final tier = entry.value;
                return Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(0xFFBDD3FF), width: 0.8)),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: tier['min'],
                          keyboardType: TextInputType.number,
                          decoration: InputDecoration(labelText: 'Min Qty Tier ${i + 1}', hintText: 'misal: 10', helperText: 'minimal 2', border: const OutlineInputBorder(), isDense: true),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextFormField(
                          controller: tier['harga'],
                          keyboardType: TextInputType.number,
                          decoration: InputDecoration(labelText: 'Harga Satuan Tier ${i + 1}', hintText: 'misal: 4500', border: const OutlineInputBorder(), isDense: true),
                        ),
                      ),
                      const SizedBox(width: 6),
                      IconButton(
                        icon: const Icon(Icons.remove_circle_outline, color: Color(0xFFB91C1C)),
                        tooltip: 'Hapus tier ini',
                        onPressed: isSubmitting ? null : () => _hapusTierGrosir(i),
                      ),
                    ],
                  ),
                );
              }),

              const SizedBox(height: 24),

              if (isSubmitting) ...[
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(color: const Color(0xFFEAF0F7), borderRadius: BorderRadius.circular(10), border: Border.all(color: const Color(0xFFBDD5ED))),
                  child: Row(
                    children: [
                      const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF0B2342))),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          _selectedImageBytes != null ? 'Sedang mengunggah foto & menyimpan data produk (maks. 30 dtk)...' : 'Sedang menyimpan data produk...',
                          style: const TextStyle(fontSize: 13, color: Color(0xFF1E40AF), fontWeight: FontWeight.w500),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
              ],

              SizedBox(
                width: double.infinity,
                height: 50,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF0B2342),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  onPressed: (isSubmitting || _isPreparingImage) ? null : _submit,
                  child: isSubmitting
                      ? Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2)),
                            const SizedBox(width: 10),
                            Text(_isEditMode ? 'Menyimpan Perubahan...' : 'Menambahkan Produk...', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
                          ],
                        )
                      : Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(_isEditMode ? Icons.save_outlined : Icons.add_circle_outline, size: 18),
                            const SizedBox(width: 8),
                            Text(_isEditMode ? 'Simpan Perubahan' : 'Tambahkan Produk', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
                          ],
                        ),
                ),
              ),
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildImageSection() {
    final bool hasNewImage = _selectedImageBytes != null;
    final bool hasExistingImage = _isEditMode && !_gambarDihapus && widget.produk?.gambar != null && widget.produk!.gambar!.isNotEmpty;
    final isSubmitting = ref.watch(formProdukLoadingProvider);
    final isDeletingGambar = ref.watch(isDeletingGambarProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionTitle('Foto Produk', Icons.photo_camera_back_outlined),
        const SizedBox(height: 10),
        _sectionCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (hasNewImage) ...[
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: Stack(
                    children: [
                      Image.memory(_selectedImageBytes!, width: double.infinity, height: 180, fit: BoxFit.cover),
                      Positioned(
                        top: 8, left: 8,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(color: const Color(0xFF16754B), borderRadius: BorderRadius.circular(6)),
                          child: Text(
                            _selectedImageSizeLabel.isNotEmpty ? 'Gambar Baru ($_selectedImageSizeLabel)' : 'Gambar Baru Dipilih',
                            style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        icon: const Icon(Icons.photo_library_outlined, size: 18),
                        label: const Text('Ganti Gambar Lain'),
                        onPressed: (isSubmitting || _isPreparingImage) ? null : _pickImage,
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton(
                      icon: const Icon(Icons.delete_outline, color: Color(0xFFB91C1C)),
                      tooltip: 'Batalkan pilihan gambar ini',
                      onPressed: (isSubmitting || _isPreparingImage) ? null : _clearSelectedImage,
                    ),
                  ],
                ),
              ] else if (hasExistingImage) ...[
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: Stack(
                    children: [
                      ProdukImageWidget(imageUrl: widget.produk!.gambar, width: double.infinity, height: 180, fit: BoxFit.cover),
                      Positioned(
                        top: 8, left: 8,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(color: const Color(0xBF0D0D12), borderRadius: BorderRadius.circular(6)),
                          child: const Text('Gambar Saat Ini', style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold)),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                Text('Jika tidak diganti, gambar ini akan tetap dipertahankan.', style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        icon: const Icon(Icons.edit_outlined, size: 18),
                        label: const Text('Ganti Gambar dari Galeri'),
                        onPressed: (isSubmitting || isDeletingGambar || _isPreparingImage) ? null : _pickImage,
                      ),
                    ),
                    if (SessionPengguna.isPengelola) ...[
                      const SizedBox(width: 8),
                      isDeletingGambar
                          ? const SizedBox(
                              width: 40, height: 40,
                              child: Padding(
                                padding: EdgeInsets.all(10),
                                child: CircularProgressIndicator(strokeWidth: 2, valueColor: AlwaysStoppedAnimation(Color(0xFFB91C1C))),
                              ),
                            )
                          : IconButton(
                              icon: const Icon(Icons.delete_outline, color: Color(0xFFB91C1C)),
                              tooltip: 'Hapus gambar',
                              onPressed: isSubmitting ? null : _hapusGambarProduk,
                            ),
                    ],
                  ],
                ),
              ] else ...[
                Container(
                  width: double.infinity,
                  height: 140,
                  decoration: BoxDecoration(
                    color: const Color(0xFFF9FAFB),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFFD0D5DD)),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.add_photo_alternate_outlined, size: 40, color: Colors.grey.shade500),
                      const SizedBox(height: 8),
                      Text('Belum ada gambar produk', style: TextStyle(fontSize: 13, color: Colors.grey.shade600, fontWeight: FontWeight.w500)),
                      const SizedBox(height: 4),
                      Text('Format JPG, PNG, atau WEBP (maks. 2MB)', style: TextStyle(fontSize: 11, color: Colors.grey.shade500)),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0B2342), foregroundColor: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8))),
                    icon: const Icon(Icons.photo_library_outlined, size: 18),
                    label: Text(_isPreparingImage ? 'Memproses gambar...' : 'Pilih Gambar dari Galeri'),
                    onPressed: (isSubmitting || _isPreparingImage) ? null : _pickImage,
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _sectionTitle(String title, IconData icon) {
    return Row(
      children: [
        Icon(icon, size: 18, color: const Color(0xFF0B2342)),
        const SizedBox(width: 8),
        Text(title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Color(0xFF172033))),
      ],
    );
  }

  Widget _sectionCard({required Widget child}) {
    return Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: const BorderSide(color: Color(0xFFE5E7EB), width: 1.0)),
      child: Padding(padding: const EdgeInsets.all(16), child: child),
    );
  }
}
