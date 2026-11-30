import 'package:flutter/material.dart';

import '../core/domain.dart';
import '../core/location.dart';
import '../data/location_service.dart';
import '../shared/map_view.dart';
import '../shared/widgets.dart';

class LocationPicker extends StatefulWidget {
  final double latitude, longitude;
  const LocationPicker({super.key, this.latitude = 31.5204, this.longitude = 74.3587});

  @override
  State<LocationPicker> createState() => _LocationPickerState();
}

class _LocationPickerState extends State<LocationPicker> {
  late GeoPoint selected;
  late final TextEditingController latitude, longitude;

  @override
  void initState() {
    super.initState();
    selected = GeoPoint(widget.latitude, widget.longitude);
    latitude = TextEditingController(text: '${selected.latitude}');
    longitude = TextEditingController(text: '${selected.longitude}');
  }

  void choose(GeoPoint point) => setState(() {
    selected = point;
    latitude.text = '${point.latitude}';
    longitude.text = '${point.longitude}';
  });

  @override
  void dispose() {
    latitude.dispose();
    longitude.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Choose a location')),
    body: PageBody(padding: const EdgeInsets.all(24), children: [
      Text('Tap the map to choose your location', style: Theme.of(context).textTheme.titleLarge),
      PncMap(
        center: selected,
        height: 320,
        zoom: 14,
        label: 'Choose a location on the map',
        onTap: choose,
        pins: [MapPin(id: 'selected', point: selected, label: 'Selected location')],
      ),
      TaskButton(label: 'Use my current location', outlined: true, task: (_) async {
        final point = await LocationService.current();
        if (mounted) choose(point);
      }),
      const Text('You can also enter coordinates. Location permission is optional.'),
      TextField(controller: latitude,
        keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
        decoration: const InputDecoration(labelText: 'Latitude')),
      TextField(controller: longitude,
        keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
        decoration: const InputDecoration(labelText: 'Longitude')),
      OutlinedButton(onPressed: () {
        try {
          choose(GeoPoint(latitude.text, longitude.text));
        } on FormatException catch (error) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.message)));
        }
      }, child: const Text('Show coordinates on map')),
    ]),
    bottomNavigationBar: SafeArea(top: false, child: Padding(
      padding: const EdgeInsets.all(16),
      child: TaskButton(label: 'Use this location', task: (_) async {
        final point = GeoPoint(latitude.text, longitude.text);
        Navigator.pop<Json>(context, point.toJson());
      }),
    )),
  );
}
