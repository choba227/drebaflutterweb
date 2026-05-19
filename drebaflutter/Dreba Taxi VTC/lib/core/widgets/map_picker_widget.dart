import 'package:flutter/material.dart';
import 'map_widget.dart';

class MapPickerWidget extends StatelessWidget {
  final String label;
  final String? initialAddress;
  final double? initialLat;
  final double? initialLng;
  final Function(double lat, double lng, String address) onLocationSelected;
  final TextEditingController? addressController;

  const MapPickerWidget({
    super.key,
    required this.label,
    this.initialAddress,
    this.initialLat,
    this.initialLng,
    required this.onLocationSelected,
    this.addressController,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 8),
        if (addressController != null)
          TextField(
            controller: addressController,
            decoration: InputDecoration(
              hintText: 'Saisissez une adresse ou sélectionnez sur la carte',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: addressController!.text.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.clear),
                      onPressed: () {
                        addressController!.clear();
                      },
                    )
                  : null,
            ),
          ),
        const SizedBox(height: 12),
        Container(
          height: 300,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.grey[300]!),
          ),
          clipBehavior: Clip.antiAlias,
          child: MapWidget(
            initialLat: initialLat,
            initialLng: initialLng,
            markerTitle: label,
            onLocationSelected: (lat, lng, address) {
              if (addressController != null) {
                addressController!.text = address;
              }
              onLocationSelected(lat, lng, address);
            },
            showMyLocationButton: true,
            showClearButton: true,
          ),
        ),
      ],
    );
  }
}
