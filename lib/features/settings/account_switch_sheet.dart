import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../ui/language.dart';

import '../../data/account.dart';
import '../../innertube/models.dart';
import '../../ui/widgets/thumbnail.dart';

Future<bool?> showAccountSwitchSheet(BuildContext context, AccountInfo? account) => showModalBottomSheet<bool>(
  context: context,
  useRootNavigator: true,
  useSafeArea: true,
  showDragHandle: false,
  clipBehavior: Clip.antiAlias,
  isScrollControlled: true,
  isDismissible: false,
  enableDrag: false,
  builder: (_) => AccountSwitchSheet(active: account),
);

class AccountSwitchSheet extends ConsumerStatefulWidget {
  const AccountSwitchSheet({super.key, required this.active});

  final AccountInfo? active;

  @override
  ConsumerState<AccountSwitchSheet> createState() => AccountSwitchSheetState();
}

class AccountSwitchSheetState extends ConsumerState<AccountSwitchSheet> {
  late Future<List<AccountChannel>> _channels;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _channels = ref.read(authProvider.notifier).availableChannels();
  }

  Future<void> _select(AccountChannel channel) async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      if (await ref.read(authProvider.notifier).switchChannel(channel)) {
        if (mounted) Navigator.of(context).pop(true);
        return;
      }
    } catch (_) {
      // Keep the current channel if YouTube cannot confirm the selected identity.
    }
    if (!mounted) return;
    setState(() {
      _saving = false;
      _error = 'YouTube no confirmó el cambio. Tu canal actual sigue activo.';
    });
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_saving,
    child: SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .68),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              dense: true,
              visualDensity: VisualDensity.compact,
              title: Text(
                'Cuentas',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
              ),
              trailing: IconButton(
                tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
                onPressed: _saving ? null : () => Navigator.of(context).pop(),
                icon: const Icon(Icons.close),
              ),
            ),
            if (_saving) const LinearProgressIndicator(minHeight: 2) else const Divider(height: 1),
            if (_error case final message?)
              Padding(
                padding: const EdgeInsets.all(12),
                child: Text(message, style: TextStyle(color: Theme.of(context).colorScheme.error)),
              ),
            Flexible(
              child: FutureBuilder<List<AccountChannel>>(
                future: _channels,
                builder: (context, snapshot) {
                  if (snapshot.connectionState != ConnectionState.done) {
                    return const Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator());
                  }
                  final channels = snapshot.data ?? const [];
                  if (channels.isEmpty) {
                    return Padding(
                      padding: const EdgeInsets.all(18),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            snapshot.hasError
                                ? 'No se pudieron cargar tus canales.'
                                : 'YouTube no devolvió canales para esta cuenta.',
                          ),
                          TextButton(
                            onPressed: () => setState(() {
                              _channels = ref.read(authProvider.notifier).availableChannels();
                            }),
                            child: Text(context.ym('Retry')),
                          ),
                        ],
                      ),
                    );
                  }
                  final active = widget.active;
                  final hasActiveMatch = active != null && channels.any((channel) => channel.matches(active));
                  return ListView.builder(
                    padding: const EdgeInsets.only(bottom: 8),
                    shrinkWrap: true,
                    itemCount: channels.length,
                    itemBuilder: (context, index) {
                      final channel = channels[index];
                      final profile = channel.profile;
                      final selected = hasActiveMatch ? channel.matches(active) : channel.selected;
                      final details = {profile.handle, channel.details}.whereType<String>().join(' · ');
                      return ListTile(
                        dense: true,
                        visualDensity: VisualDensity.compact,
                        minTileHeight: 48,
                        leading: profile.photos.isEmpty
                            ? const CircleAvatar(radius: 17, child: Icon(Icons.person, size: 19))
                            : YtImage(thumbnails: profile.photos, size: 34, circle: true),
                        title: Text(profile.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                        subtitle: details.isEmpty ? null : Text(details, maxLines: 1, overflow: TextOverflow.ellipsis),
                        selected: selected,
                        trailing: selected ? const Icon(Icons.check) : null,
                        enabled: selected || channel.enabled,
                        onTap: _saving || selected || !channel.enabled ? null : () => _select(channel),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
