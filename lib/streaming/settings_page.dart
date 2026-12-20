import 'package:material_ui/material_ui.dart';

import 'stream_settings.dart';

/// Lets the tester paste the YouTube stream key.
class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key, required this.settings});

  final StreamSettings settings;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  late final _server = TextEditingController(text: widget.settings.server);
  late final _key = TextEditingController(text: widget.settings.streamKey);
  bool _showKey = false;

  @override
  void dispose() {
    _server.dispose();
    _key.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    widget.settings
      ..server = _server.text.trim()
      ..streamKey = _key.text.trim();
    await widget.settings.save();
    if (mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('YouTube stream settings')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const Text(
            'In YouTube Studio, click Create > Go live > Stream. '
            'Copy the "Stream key" and paste it below.',
          ),
          const SizedBox(height: 20),
          TextField(
            controller: _key,
            obscureText: !_showKey,
            decoration: InputDecoration(
              labelText: 'Stream key',
              border: const OutlineInputBorder(),
              suffixIcon: IconButton(
                icon: Icon(_showKey ? Icons.visibility_off : Icons.visibility),
                onPressed: () => setState(() => _showKey = !_showKey),
              ),
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _server,
            decoration: const InputDecoration(
              labelText: 'Server URL',
              helperText: 'Leave as is for YouTube',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 24),
          FilledButton(onPressed: _save, child: const Text('Save')),
        ],
      ),
    );
  }
}
