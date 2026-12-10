import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/found_keys.dart';
import '../data/my_data.dart';
import '../providers/auth_provider.dart';
import '../providers/language_provider.dart';
import '../providers/premium_provider.dart';
import '../services/api_service.dart';
import '../services/sync_service.dart';
import '../theme/app_theme.dart';
import '../widgets/edge_scroll.dart';
import '../widgets/dotted_background.dart';
import '../widgets/press_scale.dart';
import '../widgets/top_bar.dart';
import 'account_exists_screen.dart';

/// « Mes données » (chantier 9, lot 5, case 79), in the settings of every
/// account: where the data is, the devices that opened the account, and
/// what follows a change of phone — only what the app knows, never a
/// promise it cannot keep (it can verify neither iCloud Keychain nor a
/// backup, case 92). The texts are lib/data/my_data.dart's.
class MyDataScreen extends StatefulWidget {
  /// [ Créer mon compte ] (the settings' own door).
  final VoidCallback onCreateAccount;

  const MyDataScreen({super.key, required this.onCreateAccount});

  @override
  State<MyDataScreen> createState() => _MyDataScreenState();
}

class _MyDataScreenState extends State<MyDataScreen> {
  List<Map<String, dynamic>>? _devices;
  DateTime? _lastSyncAt;
  List<FoundAccount> _others = const [];

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final auth = context.read<AuthProvider>();
    final sync = context.read<SyncService?>();
    final lastSyncAt = await sync?.lastSyncAt();
    if (mounted) setState(() => _lastSyncAt = lastSyncAt);
    // What only the server knows: the devices, and what the keys found open.
    final devices = await auth.devices();
    if (mounted) setState(() => _devices = devices);
    final others = await auth.othersFound();
    if (mounted) setState(() => _others = others);
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LanguageProvider>();
    final auth = context.watch<AuthProvider>();
    final engine = context.watch<SyncService?>()?.engine.value;
    final premium = context.watch<PremiumProvider?>();
    final data = myData(
      device: ApiService.device,
      invisible: auth.isInvisible,
      methods: auth.methods,
      email: auth.email,
      pending: engine?.pendingCount ?? 0,
      offline: engine?.isOffline ?? auth.isOffline,
      lastSyncAt: _lastSyncAt,
      devices: _devices,
      // A purchase of the store — the spec's « un achat sans compte » —, not
      // whatever makes the app Premium (review of lot 5, M16).
      purchaseWithoutAccount: auth.isInvisible && (premium?.hasPurchase ?? false),
      othersFound: _others.isNotEmpty,
      now: DateTime.now(),
      t: lang.t,
      date: lang.shortDate,
    );
    return PaperPage(
      body: SafeArea(
        bottom: false, // the scroll runs to the edge (edgeScrollPadding)
        child: Column(
          children: [
            TopBar(onBack: () => Navigator.of(context).pop(), title: lang.t('mydata.title')),
            Expanded(
              child: ListView(
                padding: edgeScrollPadding(context, const EdgeInsets.fromLTRB(24, 12, 24, 32)),
                children: [
                  _section(lang.t('mydata.where'), [for (final l in data.where) _line(l)]),
                  if (data.devices.isNotEmpty) _section(lang.t('mydata.devices'), [for (final l in data.devices) _line(l)]),
                  _section(lang.t('mydata.change'), [
                    for (final l in data.change) ...[
                      _line(l),
                      if (l.action == MyDataAction.createAccount)
                        Padding(
                          padding: const EdgeInsets.only(top: 4, bottom: 8),
                          child: _button(lang.t('identity.create'), () {
                            Navigator.of(context).pop();
                            widget.onCreateAccount();
                          }),
                        ),
                    ],
                  ]),
                  // Case 81: trackers of another account whose key is on this phone.
                  if (data.others)
                    _section(lang.t('mydata.others'), [
                      for (final found in _others)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: _button(lang.t('mydata.others.see'), () {
                            Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => AccountExistsScreen(found: found)));
                          }),
                        ),
                    ]),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _section(String title, List<Widget> lines) => Padding(
        padding: const EdgeInsets.only(bottom: 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(title, style: AppFonts.pixel(fontSize: 13, color: AppColors.subtitle)),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 4),
              decoration: BoxDecoration(
                color: AppColors.shell,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: AppColors.shellBorder),
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: lines),
            ),
          ],
        ),
      );

  /// A label and what the app knows of it; a sentence alone when it has no label.
  Widget _line(MyDataLine line) {
    final label = AppFonts.dot(fontSize: 13, color: AppColors.text);
    final value = AppFonts.dot(fontSize: 13, color: AppColors.textMuted);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: line.label.isEmpty
          ? Text(line.value, style: label)
          : Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 5, child: Text(line.label, style: label)),
                const SizedBox(width: 12),
                Expanded(flex: 6, child: Text(line.value, style: value)),
              ],
            ),
    );
  }

  Widget _button(String label, VoidCallback onTap) => PressScale(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
          decoration: BoxDecoration(
            color: AppColors.inputBg,
            border: Border.all(color: AppColors.inputBorder),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Center(child: Text(label, textAlign: TextAlign.center, style: AppFonts.pixel(fontSize: 12, color: AppColors.text))),
        ),
      );
}
