import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

/// Widget pemilih titik lokasi berbasis OpenStreetMap (`flutter_map`).
/// Mendukung:
/// - Kontrol posisi & zoom terprogram melalui [mapController]
/// - Mode terkunci ([interactive] = false) saat izin lokasi Android belum diberikan
/// - Tap peta & drag-and-drop marker saat [interactive] = true
class OsmLocationPicker extends StatefulWidget {
  final ValueNotifier<LatLng> coordinateNotifier;
  final MapController? mapController;
  final double initialZoom;
  final bool interactive;
  final bool showMarker;
  final ValueChanged<LatLng>? onCoordinatePicked;
  final VoidCallback? onInteractionBlocked;

  const OsmLocationPicker({
    super.key,
    required this.coordinateNotifier,
    this.mapController,
    this.initialZoom = 13.5,
    this.interactive = true,
    this.showMarker = true,
    this.onCoordinatePicked,
    this.onInteractionBlocked,
  });

  @override
  State<OsmLocationPicker> createState() => _OsmLocationPickerState();
}

class _OsmLocationPickerState extends State<OsmLocationPicker> {
  late final MapController _controller;
  Offset? _dragScreenOffset;

  @override
  void initState() {
    super.initState();
    _controller = widget.mapController ?? MapController();
  }

  void _updateFromGlobalDrag(Offset globalPosition) {
    if (!widget.interactive) return;
    final renderBox = context.findRenderObject() as RenderBox?;
    if (renderBox == null) return;
    final local = renderBox.globalToLocal(globalPosition);
    _dragScreenOffset = local;
    try {
      final latLng = _controller.camera.screenOffsetToLatLng(local);
      widget.coordinateNotifier.value = latLng;
    } catch (_) {
      // Abaikan jika kamera peta belum siap
    }
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<LatLng>(
      valueListenable: widget.coordinateNotifier,
      builder: (context, point, _) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              height: 250,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: widget.interactive
                      ? const Color(0xFF0B2342).withValues(alpha: 0.25)
                      : const Color(0xFFE5E7EB),
                ),
              ),
              clipBehavior: Clip.antiAlias,
              child: Stack(
                children: [
                  FlutterMap(
                    mapController: _controller,
                    options: MapOptions(
                      initialCenter: point,
                      initialZoom: widget.initialZoom,
                      interactionOptions: InteractionOptions(
                        flags: widget.interactive
                            ? InteractiveFlag.all
                            : InteractiveFlag.none,
                      ),
                      onTap: (_, latLng) {
                        if (!widget.interactive) {
                          widget.onInteractionBlocked?.call();
                          return;
                        }
                        widget.coordinateNotifier.value = latLng;
                        widget.onCoordinatePicked?.call(latLng);
                      },
                    ),
                    children: [
                      TileLayer(
                        urlTemplate:
                            'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                        userAgentPackageName: 'com.atkmart.atkmart_mobile',
                      ),
                      if (widget.showMarker)
                        MarkerLayer(
                          markers: [
                            Marker(
                              point: point,
                              width: 52,
                              height: 52,
                              alignment: Alignment.topCenter,
                              child: GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onPanStart: widget.interactive
                                    ? (details) => _updateFromGlobalDrag(
                                        details.globalPosition)
                                    : null,
                                onPanUpdate: widget.interactive
                                    ? (details) => _updateFromGlobalDrag(
                                        details.globalPosition)
                                    : null,
                                onPanEnd: widget.interactive
                                    ? (_) {
                                        if (_dragScreenOffset != null) {
                                          _dragScreenOffset = null;
                                          widget.onCoordinatePicked?.call(
                                            widget.coordinateNotifier.value,
                                          );
                                        }
                                      }
                                    : null,
                                child: const Tooltip(
                                  message:
                                      'Geser pin untuk menyesuaikan lokasi',
                                  child: Icon(
                                    Icons.location_pin,
                                    color: Color(0xFFB91C1C),
                                    size: 44,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                    ],
                  ),
                  if (!widget.interactive)
                    Positioned.fill(
                      child: Material(
                        color: const Color(0xFF0F172A).withValues(alpha: 0.42),
                        child: InkWell(
                          onTap: widget.onInteractionBlocked,
                          child: Center(
                            child: Container(
                              margin:
                                  const EdgeInsets.symmetric(horizontal: 20),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 12,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(12),
                                boxShadow: const [
                                  BoxShadow(
                                    color: Color(0x26000000),
                                    blurRadius: 12,
                                    offset: Offset(0, 4),
                                  ),
                                ],
                              ),
                              child: const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.my_location_rounded,
                                    color: Color(0xFF0B2342),
                                    size: 20,
                                  ),
                                  SizedBox(width: 10),
                                  Flexible(
                                    child: Text(
                                      'Ketuk untuk mengaktifkan pemilihan titik di peta',
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w700,
                                        color: Color(0xFF0B2342),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            Text(
              widget.interactive
                  ? 'Ketuk peta atau geser pin merah (${point.latitude.toStringAsFixed(6)}, ${point.longitude.toStringAsFixed(6)})'
                  : 'Peta terkunci sampai izin lokasi diberikan. Anda tetap dapat memilih Kecamatan & Kelurahan secara manual.',
              style: const TextStyle(fontSize: 11.5, color: Color(0xFF6B7280)),
            ),
          ],
        );
      },
    );
  }
}
