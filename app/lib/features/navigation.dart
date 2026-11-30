import 'package:flutter/material.dart';

import '../core/directions.dart';
import '../core/domain.dart';
import '../core/location.dart';
import '../core/session.dart';
import '../data/directions_repository.dart';
import '../data/location_service.dart';
import '../shared/map_view.dart';
import '../shared/widgets.dart';
import 'location_picker.dart';

class DirectionsPage extends StatefulWidget {
  final String bookingId;
  final Future<RouteGuide> Function(String, GeoPoint)? routeLoader;
  const DirectionsPage({super.key, required this.bookingId, this.routeLoader});

  @override
  State<DirectionsPage> createState() => _DirectionsPageState();
}

class _DirectionsPageState extends State<DirectionsPage> {
  RouteGuide? guide;
  String? routeError;
  bool calculating = false;

  Future<void> requestRoute(Future<GeoPoint?> Function() chooseOrigin) async {
    if (calculating) return;
    setState(() => calculating = true);
    try {
      final origin = await chooseOrigin();
      if (origin != null && mounted) await calculate(origin);
    } finally {
      if (mounted) setState(() => calculating = false);
    }
  }

  Future<void> calculate(GeoPoint origin) async {
    setState(() {guide = null; routeError = null;});
    try {
      final load = widget.routeLoader ?? DirectionsRepository(AppScope.of(context).api).calculate;
      final result = await load(widget.bookingId, origin);
      if (mounted) setState(() => guide = result);
    } catch (error) {
      if (mounted) setState(() => routeError = friendlyError(error));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Directions')),
    body: QueryView(
      action: 'directions_context',
      data: {'id': widget.bookingId},
      builder: (context, value) {
        final data = object(value);
        final point = GeoPoint.tryFromJson(data);
        final route = guide;
        final address = route?.destination.address ?? '${data['address'] ?? 'Booked destination'}';
        final access = route?.destination.accessInstructions ?? '${data['access_instructions'] ?? ''}';
        return CustomScrollView(slivers: [
          SliverToBoxAdapter(child: Center(child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: Padding(padding: const EdgeInsets.all(24), child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Facts({'Booked destination': address, 'Access instructions': access}),
                const SizedBox(height: 16),
                if (point != null) ...[
                  PncMap(
                    center: route?.destination.point ?? point,
                    height: 340,
                    label: 'Road directions to your booked destination',
                    route: route?.points ?? const [],
                    pins: [
                      MapPin(id: 'destination', point: route?.destination.point ?? point,
                        label: 'Booked destination: $address'),
                      if (route != null) MapPin(id: 'origin', point: route.origin, label: 'Selected starting location'),
                    ],
                  ),
                  const SizedBox(height: 16),
                  const Info('Calculating directions sends your chosen starting point and booked destination to the FOSSGIS routing service. Location permission is optional.'),
                  const SizedBox(height: 16),
                  TaskButton(label: 'Get route from current location', enabled: !calculating,
                    task: (_) => requestRoute(LocationService.current)),
                  const SizedBox(height: 12),
                  TaskButton(label: 'Choose a starting location', outlined: true, enabled: !calculating,
                    task: (_) => requestRoute(() async {
                      final selected = await openPage<Json>(context, const LocationPicker());
                      return selected == null ? null : GeoPoint.fromJson(selected);
                    })),
                ] else
                  const Info('Map coordinates are unavailable. Your booked address and access instructions remain available.', warning: true),
                if (routeError != null) Padding(
                  padding: const EdgeInsets.only(top: 16),
                  child: Info(routeError!, warning: true),
                ),
                if (route != null) ...[
                  const SizedBox(height: 16),
                  Facts({'Road distance': route.distanceLabel, 'Estimated travel time': route.durationLabel}),
                  TextButton(
                    onPressed: () => openMapInformation(context, 'https://routing.openstreetmap.de/about.html'),
                    child: const Text('Routing: OSRM / FOSSGIS'),
                  ),
                  const Info('Follow road signs and traffic conditions. Road routes and travel times are estimates.'),
                  const SizedBox(height: 16),
                  Text('Turn by turn directions', style: Theme.of(context).textTheme.titleLarge),
                ],
              ],
            )),
          ))),
          if (route != null) SliverPadding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
            sliver: SliverList.builder(
              itemCount: route.steps.length,
              itemBuilder: (context, index) {
                final step = route.steps[index];
                return Center(child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 760),
                  child: ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: CircleAvatar(child: Text('${index + 1}')),
                    title: Text(step.instruction),
                    subtitle: Text('${step.distanceMeters.round()} m'),
                  ),
                ));
              },
            ),
          ),
        ]);
      },
    ),
  );
}
