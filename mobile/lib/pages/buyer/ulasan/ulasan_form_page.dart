import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../../../api/layanan_api.dart';

class UlasanFormPage extends StatefulWidget {
  final int pesananDetailId;
  final String namaProduk;

  const UlasanFormPage({
    super.key,
    required this.pesananDetailId,
    required this.namaProduk,
  });

  @override
  State<UlasanFormPage> createState() => _UlasanFormPageState();
}

class _UlasanFormPageState extends State<UlasanFormPage> {
  final _komentarController = TextEditingController();
  final _picker = ImagePicker();
  int _rating = 5;
  final List<XFile> _selectedPhotos = [];
  bool _submitting = false;

  Future<void> _pickPhoto(ImageSource source) async {
    if (_selectedPhotos.length >= 5) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Maksimal 5 foto per ulasan')),
      );
      return;
    }
    final picked = await _picker.pickImage(
      source: source,
      maxWidth: 1280,
      maxHeight: 1280,
      imageQuality: 80,
    );
    if (picked != null && mounted) {
      setState(() => _selectedPhotos.add(picked));
    }
  }

  Future<void> _submit() async {
    setState(() => _submitting = true);
    try {
      await LayananApi.kirimUlasan(
        pesananDetailId: widget.pesananDetailId,
        rating: _rating,
        komentar: _komentarController.text.trim(),
        photoPaths: _selectedPhotos.map((f) => f.path).toList(),
      );
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _submitting = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
      );
    }
  }

  @override
  void dispose() {
    _komentarController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Beri Ulasan')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            widget.namaProduk,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 16),
          const Text('Rating Produk'),
          Row(
            children: List.generate(5, (i) {
              final star = i + 1;
              return IconButton(
                icon: Icon(
                  star <= _rating ? Icons.star : Icons.star_border,
                  color: Colors.amber,
                  size: 32,
                ),
                onPressed: () => setState(() => _rating = star),
              );
            }),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _komentarController,
            maxLines: 4,
            decoration: const InputDecoration(
              labelText: 'Komentar (opsional)',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              OutlinedButton.icon(
                onPressed: _submitting ? null : () => _pickPhoto(ImageSource.gallery),
                icon: const Icon(Icons.photo_library),
                label: const Text('Galeri'),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                onPressed: _submitting ? null : () => _pickPhoto(ImageSource.camera),
                icon: const Icon(Icons.camera_alt),
                label: const Text('Kamera'),
              ),
            ],
          ),
          if (_selectedPhotos.isNotEmpty) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: List.generate(_selectedPhotos.length, (i) {
                return Stack(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: Image.file(
                        File(_selectedPhotos[i].path),
                        width: 72,
                        height: 72,
                        fit: BoxFit.cover,
                      ),
                    ),
                    Positioned(
                      top: 0,
                      right: 0,
                      child: GestureDetector(
                        onTap: () => setState(() => _selectedPhotos.removeAt(i)),
                        child: const CircleAvatar(
                          radius: 10,
                          backgroundColor: Colors.red,
                          child: Icon(Icons.close, size: 12, color: Colors.white),
                        ),
                      ),
                    ),
                  ],
                );
              }),
            ),
          ],
          const SizedBox(height: 24),
          ElevatedButton(
            onPressed: _submitting ? null : _submit,
            child: Text(_submitting ? 'Mengirim...' : 'Kirim Ulasan'),
          ),
        ],
      ),
    );
  }
}
