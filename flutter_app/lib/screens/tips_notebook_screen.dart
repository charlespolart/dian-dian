import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/tips.dart';
import '../providers/language_provider.dart';
import '../services/tip_journal.dart';
import '../theme/app_theme.dart';
import '../widgets/edge_scroll.dart';
import '../widgets/dotted_background.dart';
import '../widgets/press_scale.dart';
import '../widgets/top_bar.dart';

/// Réglages › Astuces (chantier 8, spec « Le carnet d'astuces »; the
/// mock-ups): the path's tips in order, ✓ for those known, « MONTRER »
/// otherwise; the bar; the four gestures off the path. « Montrer » closes
/// the notebook and hands the tip to [onShow], which plays it at its place.
class TipsNotebookScreen extends StatelessWidget {
  final void Function(TipId id) onShow;
  const TipsNotebookScreen({super.key, required this.onShow});

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LanguageProvider>();
    final journal = Provider.of<TipJournal?>(context);
    bool known(TipId t) => journal?.known(t) ?? false;
    final path = TipId.path;
    final found = path.where(known).length;
    return PaperPage(
      // The app's back and title, as on every screen (2.0.0, device test: Material's bar was larger, silent).
      body: SafeArea(
        bottom: false, // the scroll runs to the edge (edgeScrollPadding)
        child: Column(
          children: [
            TopBar(onBack: () => Navigator.of(context).maybePop(), title: lang.t('settings.tips').toUpperCase()),
            Expanded(
              child: ListView(
                padding: edgeScrollPadding(context, const EdgeInsets.fromLTRB(16, 8, 16, 24)),
                children: [
                  _group(
                    title: lang.t('settings.tips').toUpperCase(),
                    children: [
                      Text(lang.t('tips.found').replaceAll('{n}', '$found').replaceAll('{total}', '${path.length}'), style: AppFonts.dot(fontSize: 13, color: AppColors.text)),
                      const SizedBox(height: 6),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(3),
                        child: Container(
                          height: 6,
                          color: AppColors.dotEmpty,
                          alignment: Alignment.centerLeft,
                          child: FractionallySizedBox(
                            key: const Key('tips.bar'),
                            widthFactor: path.isEmpty ? 0 : found / path.length,
                            child: Container(color: AppColors.accent),
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      for (final t in path) _row(context, lang, t, known(t)),
                    ],
                  ),
                  const SizedBox(height: 12),
                  _group(
                    title: lang.t('tips.others'),
                    children: [for (final t in TipId.gestures) _row(context, lang, t, known(t))],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _group({required String title, required List<Widget> children}) => Container(
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
        decoration: BoxDecoration(
          color: AppColors.shell,
          border: Border.all(color: AppColors.shellBorder),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(title, style: AppFonts.pixel(fontSize: 10, color: AppColors.textMuted)),
            const SizedBox(height: 8),
            ...children,
          ],
        ),
      );

  // Every line 44 pt high, « MONTRER » a target as tall (it was 23 pt: a tap a
  // few points off did nothing).
  Widget _row(BuildContext context, LanguageProvider lang, TipId t, bool known) => ConstrainedBox(
        key: Key('tips.line.${t.wire}'),
        constraints: const BoxConstraints(minHeight: 44),
        child: Row(
          children: [
            Container(
              key: known ? Key('tips.known.${t.wire}') : null,
              width: 18,
              height: 18,
              decoration: BoxDecoration(
                color: known ? AppColors.okBg : null,
                border: Border.all(color: known ? AppColors.okBorder : AppColors.tabBorder),
                borderRadius: BorderRadius.circular(5),
              ),
              child: known ? Icon(Icons.check, size: 13, color: AppColors.okText) : null,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(lang.t('tips.name.${t.wire}'), style: AppFonts.dot(fontSize: 14, color: known ? AppColors.text : AppColors.textMuted)),
            ),
            if (!known)
              PressScale(
                key: Key('tips.show.${t.wire}'),
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  Navigator.of(context).pop();
                  onShow(t);
                },
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 44),
                  child: Center(
                    widthFactor: 1,
                    heightFactor: 1,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                      decoration: BoxDecoration(
                        color: Color.lerp(AppColors.accent, AppColors.shell, 0.88),
                        border: Border.all(color: AppColors.accent),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(lang.t('tips.show'), style: AppFonts.pixel(fontSize: 9, color: AppColors.text)),
                    ),
                  ),
                ),
              ),
          ],
        ),
      );
}

/// The line « Astuces » of Réglages, with « x sur 6 »: it opens the notebook.
class TipsSettingsLine extends StatelessWidget {
  final void Function(TipId id) onShow;
  const TipsSettingsLine({super.key, required this.onShow});

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LanguageProvider>();
    final journal = Provider.of<TipJournal?>(context);
    final found = TipId.path.where((t) => journal?.known(t) ?? false).length;
    return PressScale(
      onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => TipsNotebookScreen(onShow: onShow))),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 12),
        decoration: BoxDecoration(
          color: AppColors.shell,
          border: Border.all(color: AppColors.shellBorder),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Row(
          children: [
            Expanded(child: Text(lang.t('settings.tips'), style: AppFonts.dot(fontSize: 14, color: AppColors.text))),
            Text(lang.t('tips.count').replaceAll('{n}', '$found').replaceAll('{total}', '${TipId.path.length}'), style: AppFonts.dot(fontSize: 13, color: AppColors.accent)),
            const SizedBox(width: 8),
            Text('>', style: AppFonts.pixel(fontSize: 12, color: AppColors.textMuted)),
          ],
        ),
      ),
    );
  }
}

