import 'dart:async';

import 'package:flutter/material.dart';

import '../core/domain.dart';
import '../core/location.dart';
import '../core/theme.dart';
import '../data/location_service.dart';
import '../data/places_service.dart';
import '../shared/map_view.dart';
import '../shared/widgets.dart';

class LocationPicker extends StatefulWidget {
  final double latitude, longitude;
  const LocationPicker({
    super.key,
    this.latitude = 31.5204,
    this.longitude = 74.3587,
  });

  @override
  State<LocationPicker> createState() => _LocationPickerState();
}

class _LocationPickerState extends State<LocationPicker> {
  late GeoPoint selected;
  late final TextEditingController latitude, longitude;
  String? _addressLabel;
  bool _resolving = false;
  int _lookupGen = 0;

  @override
  void initState() {
    super.initState();
    selected = GeoPoint(widget.latitude, widget.longitude);
    latitude = TextEditingController(text: selected.latitude.toStringAsFixed(5));
    longitude = TextEditingController(
      text: selected.longitude.toStringAsFixed(5),
    );
    unawaited(_resolveAddress(selected));
  }

  void choose(GeoPoint point) {
    setState(() {
      selected = point;
      latitude.text = point.latitude.toStringAsFixed(5);
      longitude.text = point.longitude.toStringAsFixed(5);
    });
    unawaited(_resolveAddress(point));
  }

  Future<void> _resolveAddress(GeoPoint point) async {
    final gen = ++_lookupGen;
    if (mounted) setState(() => _resolving = true);
    try {
      final resolved = await PlacesService().reverseGeocode(point);
      if (!mounted || gen != _lookupGen) return;
      setState(() {
        _addressLabel = resolved;
        _resolving = false;
      });
    } catch (_) {
      if (mounted && gen == _lookupGen) {
        setState(() => _resolving = false);
      }
    }
  }

  @override
  void dispose() {
    latitude.dispose();
    longitude.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final colors = t.colorScheme;
    final accent = PncAccentTheme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Choose a location')),
      body: PageBody(
        padding: const EdgeInsets.all(16),
        children: [
          PncMap(
            center: selected,
            height: 360,
            zoom: 14.5,
            label: 'Tap anywhere on the map to choose a location',
            onTap: choose,
            pins: [
              MapPin(
                id: 'selected',
                point: selected,
                label: _addressLabel ?? 'Selected location',
                badgeText: 'Selected',
                selected: true,
              ),
            ],
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: colors.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: accent.hairline),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.location_on_rounded,
                  size: 20,
                  color: colors.primary,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    _resolving
                        ? 'Finding street address…'
                        : (_addressLabel ?? 'Tap the map to move the pin'),
                    style: t.textTheme.titleSmall,
                  ),
                ),
              ],
            ),
          ),
          TaskButton(
            label: 'Use my current location',
            outlined: true,
            task: (_) async {
              final point = await LocationService.current();
              if (mounted) choose(point);
            },
          ),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: latitude,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                    signed: true,
                  ),
                  decoration: const InputDecoration(labelText: 'Latitude'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: longitude,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                    signed: true,
                  ),
                  decoration: const InputDecoration(labelText: 'Longitude'),
                ),
              ),
            ],
          ),
          OutlinedButton(
            onPressed: () {
              try {
                choose(GeoPoint(latitude.text, longitude.text));
              } on FormatException catch (error) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text(error.message)),
                );
              }
            },
            child: const Text('Show coordinates on map'),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: TaskButton(
            label: 'Use this location',
            task: (_) async {
              final point = GeoPoint(latitude.text, longitude.text);
              Navigator.pop<Json>(context, {
                ...point.toJson(),
                if (_addressLabel != null && _addressLabel!.isNotEmpty)
                  'label': _addressLabel,
              });
            },
          ),
        ),
      ),
    );
  }
}
