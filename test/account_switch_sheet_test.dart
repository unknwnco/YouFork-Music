import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:youpipe_music/data/account.dart';
import 'package:youpipe_music/features/settings/account_switch_sheet.dart';
import 'package:youpipe_music/innertube/models.dart';

const _active = AccountInfo(name: 'Canal activo', handle: '@activo');
const _other = AccountChannel(
  profile: AccountInfo(name: 'Otro canal', handle: '@otro'),
  selected: false,
  enabled: true,
);

class _TestAuth extends AuthController {
  AccountChannel? switched;

  @override
  Future<AuthState> build() async => const AuthState(signedIn: true, account: _active);

  @override
  Future<List<AccountChannel>> availableChannels() async => [
    const AccountChannel(profile: _active, selected: true, enabled: true),
    _other,
  ];

  @override
  Future<bool> switchChannel(AccountChannel target) async {
    switched = target;
    return true;
  }
}

void main() {
  testWidgets('the channel sheet marks the active channel and switches from the selected row', (tester) async {
    final auth = _TestAuth();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [authProvider.overrideWith(() => auth)],
        child: MaterialApp(
          home: Builder(
            builder: (context) =>
                TextButton(onPressed: () => showAccountSwitchSheet(context, _active), child: const Text('Abrir')),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Abrir'));
    await tester.pumpAndSettle();
    expect(find.text('Cuentas'), findsOneWidget);
    expect(find.byIcon(Icons.check), findsOneWidget);

    await tester.tap(find.text('Canal activo'));
    await tester.pumpAndSettle();
    expect(auth.switched, isNull);

    await tester.tap(find.text('Otro canal'));
    await tester.pumpAndSettle();
    expect(auth.switched, same(_other));
    expect(find.text('Cuentas'), findsNothing);
  });
}
