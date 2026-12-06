import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

/// Widget pemilih titik lokasi berbasis OpenStreetMap (tanpa setState).
class OsmLocationPicker extends StatelessWidget {
  final ValueNotifier<LatLng> coordinateNotifier;

  const OsmLocationPicker({
    super.key,
    required this.coordinateNotifier,
  });

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<LatLng>(
      valueListenable: coordinateNotifier,
      builder: (context, point, _) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              height: 220,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFFE5E7EB)),
              ),
              clipBehavior: Clip.antiAlias,
              child: FlutterMap(
                options: MapOptions(
                  initialCenter: point,
                  initialZoom: 14,
                  onTap: (_, latLng) {
                    coordinateNotifier.value = latLng;
                  },
                ),
                children: [
                  TileLayer(
                    urlTemplate:
                        'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                    userAgentPackageName: 'com.atkmart.mobile',
                  ),
                  MarkerLayer(
                    markers: [
                      Marker(
                        point: point,
                        width: 40,
                        height: 40,
                        child: const Icon(
                          Icons.location_pin,
                          color: Color(0xFFB91C1C),
                          size: 38,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Ketuk peta untuk memilih titik lokasi (${point.latitude.toStringAsFixed(5)}, ${point.longitude.toStringAsFixed(5)})',
              style: const TextStyle(fontSize: 11.5, color: Color(0xFF6B7280)),
            ),
          ],
        );
      },
    );
  }
}
