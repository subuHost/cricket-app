import 'package:material_ui/material_ui.dart';

import 'package:cricket_app/core/l10n/strings.dart';
import 'package:cricket_app/core/location/localities.dart';
import 'package:cricket_app/core/location/location_service.dart';
import 'package:cricket_app/core/providers.dart';
import 'package:cricket_app/core/widgets/common.dart';

/// Picks an area from the list, or from the phone's approximate location.
///
/// Only the area name and its 5-character geohash (about 5 km) are passed
/// on; the exact position is never kept.
class AreaPicker extends StatefulWidget {
  const AreaPicker({
    super.key,
    required this.locality,
    required this.geohash5,
    required this.onChanged,
  });

  final String locality;
  final String geohash5;
  final void Function(String locality, String geohash5) onChanged;

  @override
  State<AreaPicker> createState() => _AreaPickerState();
}

class _AreaPickerState extends State<AreaPicker> {
  bool _locating = false;

  Future<void> _useMyLocation() async {
    setState(() => _locating = true);
    await runSafely(context, () async {
      try {
        final loc = await context
            .read(locationServiceProvider)
            .coarseLocation();
        widget.onChanged(loc.locality?.name ?? '', loc.geohash5);
      } on LocationUnavailable catch (e) {
        throw Exception(tr(e.message));
      }
    });
    if (mounted) setState(() => _locating = false);
  }

  @override
  Widget build(BuildContext context) {
    final names = [for (final l in localities) l.name];
    final custom =
        widget.locality.isNotEmpty && !names.contains(widget.locality);
    final fromGps = widget.locality.isEmpty && widget.geohash5.isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DropdownButtonFormField<String>(
          key: ValueKey('${widget.locality}|${widget.geohash5}'),
          initialValue: widget.locality,
          isExpanded: true,
          decoration: InputDecoration(labelText: tr('Area')),
          items: [
            DropdownMenuItem(
              value: '',
              child: Text(fromGps ? tr('Near my location') : tr('Not set')),
            ),
            if (custom)
              DropdownMenuItem(
                value: widget.locality,
                child: Text(widget.locality),
              ),
            for (final l in localities)
              DropdownMenuItem(
                value: l.name,
                child: Text('${l.name}, ${l.city}'),
              ),
          ],
          onChanged: (v) {
            if (v == null || v == widget.locality) return;
            widget.onChanged(v, v.isEmpty ? '' : localityNamed(v)!.geohash5);
          },
        ),
        Row(
          children: [
            TextButton.icon(
              onPressed: _locating ? null : _useMyLocation,
              icon: _locating
                  ? const SizedBox.square(
                      dimension: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.my_location),
              label: Text(tr('Use my location')),
            ),
          ],
        ),
        Text(
          tr(
            'Only your area (about 5 km) is saved, never your exact location.',
          ),
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    );
  }
}
