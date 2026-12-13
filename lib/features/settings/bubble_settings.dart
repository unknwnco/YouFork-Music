import 'package:flutter/material.dart';

import '../../ui/language.dart';

import 'package:flutter/services.dart';

class BubbleSettings extends StatefulWidget {
  const BubbleSettings({super.key});

  @override
  State<BubbleSettings> createState() => _BubbleSettingsState();
}

class _BubbleSettingsState extends State<BubbleSettings> with WidgetsBindingObserver {
  static const _overlay = MethodChannel('musicverse/overlay');
  Map<String, bool>? _state;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  Future<void> _refresh() => _run();

  Future<void> _run([String? command, bool? value]) async {
    try {
      if (command != null) await _overlay.invokeMethod<void>(command, value);
      final state = await _overlay.invokeMapMethod<String, bool>('state');
      if (mounted) {
        setState(() {
          _state = state;
          _error = null;
        });
      }
    } on PlatformException {
      if (mounted) setState(() => _error = 'No se pudo actualizar la burbuja.');
    } on MissingPluginException {
      if (mounted) setState(() => _error = 'La burbuja está disponible en Android.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final enabled = _state?['enabled'] ?? false;
    final permitted = _state?['permitted'] ?? false;
    return Column(
      children: [
        SwitchListTile(
          secondary: const Icon(Icons.bubble_chart_outlined),
          title: Text(context.ym('Playback bubble')),
          subtitle: Text(context.ym('Control music when you leave YouFork Music')),
          value: enabled,
          onChanged: _state == null ? null : (value) => _run('setEnabled', value),
        ),
        if (enabled && !permitted)
          ListTile(title: Text(context.ym('Allow display over other apps')), onTap: () => _run('requestPermission')),
        if (enabled)
          SwitchListTile(
            title: Text(context.ym('Allow compact controls')),
            value: _state?['compact'] ?? false,
            onChanged: (value) => _run('setCompact', value),
          ),
        if (_error case final error?) ListTile(title: Text(error)),
      ],
    );
  }
}
