import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../data/services/api_service.dart';
import '../../../data/services/error_handler_service.dart';
import '../../../data/services/location_service.dart';

class CentreProfileScreen extends ConsumerStatefulWidget {
  const CentreProfileScreen({super.key});
  @override
  ConsumerState<CentreProfileScreen> createState() => _CentreProfileState();
}

class _CentreProfileState extends ConsumerState<CentreProfileScreen> {
  final _form = GlobalKey<FormState>();
  final _fields = <String, TextEditingController>{
    for (final key in [
      'registration_number',
      'center_name',
      'address',
      'city',
      'contact_phone',
      'contact_email',
      'timezone',
      'latitude',
      'longitude',
      'geofence_m',
    ])
      key: TextEditingController(),
  };
  bool _loading = true;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final response = await ref.read(apiServiceProvider).get('/centre');
      if (!mounted) return;
      final data = response.data as Map;
      for (final entry in _fields.entries) {
        entry.value.text = data[entry.key]?.toString() ?? '';
      }
    } catch (error) {
      if (mounted) _error = ErrorHandlerService.handle(error).message;
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _location() async {
    final location = await LocationService.getCurrentLocation();
    if (!mounted) return;
    if (location == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Location is unavailable. Enable location access or enter coordinates.',
          ),
        ),
      );
      return;
    }
    setState(() {
      _fields['latitude']!.text = location.latitude.toStringAsFixed(6);
      _fields['longitude']!.text = location.longitude.toStringAsFixed(6);
    });
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final latitude = _fields['latitude']!.text.trim();
    final longitude = _fields['longitude']!.text.trim();
    if (latitude.isEmpty != longitude.isEmpty) {
      setState(
        () =>
            _error = 'Enter both latitude and longitude, or leave both empty.',
      );
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final data = <String, dynamic>{
        for (final key in [
          'registration_number',
          'center_name',
          'address',
          'city',
          'contact_phone',
          'contact_email',
          'timezone',
        ])
          key: _fields[key]!.text.trim(),
      };
      data.addAll({
        'latitude': latitude.isEmpty ? null : double.parse(latitude),
        'longitude': longitude.isEmpty ? null : double.parse(longitude),
        'geofence_m': int.parse(_fields['geofence_m']!.text.trim()),
      });
      await ref.read(apiServiceProvider).patch('/centre', data: data);
      if (mounted)
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Centre settings saved.')));
    } catch (error) {
      if (mounted) _error = ErrorHandlerService.handle(error).message;
    }
    if (mounted) setState(() => _saving = false);
  }

  @override
  void dispose() {
    for (final field in _fields.values) {
      field.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Centre settings')),
    body: _loading
        ? const Center(child: CircularProgressIndicator())
        : Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Form(
                  key: _form,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (_error != null)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 16),
                          child: Text(
                            _error!,
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.error,
                            ),
                          ),
                        ),
                      for (final entry in <String, String>{
                        'registration_number': 'Registration number',
                        'center_name': 'Centre name',
                        'address': 'Address',
                        'city': 'City',
                        'contact_phone': 'Contact phone',
                        'contact_email': 'Contact email',
                        'timezone': 'Timezone (for example Asia/Kolkata)',
                        'latitude': 'Latitude',
                        'longitude': 'Longitude',
                        'geofence_m': 'Check-in radius in metres',
                      }.entries)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 16),
                          child: TextFormField(
                            autovalidateMode:
                                AutovalidateMode.onUserInteraction,
                            controller: _fields[entry.key],
                            enabled: !_saving,
                            decoration: InputDecoration(labelText: entry.value),
                            keyboardType:
                                {
                                  'latitude',
                                  'longitude',
                                  'geofence_m',
                                }.contains(entry.key)
                                ? const TextInputType.numberWithOptions(
                                    decimal: true,
                                    signed: true,
                                  )
                                : TextInputType.text,
                            validator: (value) {
                              final text = value?.trim() ?? '';
                              if (entry.key == 'center_name' &&
                                  (text.length < 2 || text.length > 160))
                                return 'Enter a name of 2–160 characters.';
                              if (entry.key == 'timezone' && text.isEmpty)
                                return 'Enter the centre timezone.';
                              if (entry.key == 'geofence_m') {
                                final radius = int.tryParse(text);
                                if (radius == null ||
                                    radius < 100 ||
                                    radius > 5000)
                                  return 'Enter a radius from 100 to 5000 metres.';
                              }
                              if (text.isNotEmpty &&
                                  {
                                    'latitude',
                                    'longitude',
                                  }.contains(entry.key)) {
                                final number = double.tryParse(text);
                                final bound = entry.key == 'latitude'
                                    ? 90
                                    : 180;
                                if (number == null ||
                                    !number.isFinite ||
                                    number.abs() > bound)
                                  return 'Enter a valid coordinate.';
                              }
                              return null;
                            },
                          ),
                        ),
                      OutlinedButton.icon(
                        onPressed: _saving ? null : _location,
                        icon: const Icon(Icons.my_location),
                        label: const Text('Use current location'),
                      ),
                      const SizedBox(height: 12),
                      FilledButton(
                        onPressed: _saving ? null : _save,
                        child: Text(
                          _saving ? 'Saving…' : 'Save centre settings',
                        ),
                      ),
                      TextButton(
                        onPressed: _saving ? null : _load,
                        child: const Text('Reload settings'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
  );
}
