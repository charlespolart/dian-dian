/// What a phone says when its account's Premium changed from elsewhere
/// (chantier 9, lot 4, cases 40, 43, 44, 47): the server's notices
/// `premium_moved`, `premium_ended`, `purchase_taken`, read at the next sync
/// (once, case 49). Pure; the shell shows it (lib/widgets/premium_notice_dialog.dart).
library;

/// A button under the message.
enum NoticeAction {
  /// « Créer mon compte ».
  create,

  /// « J'ai déjà un compte ».
  signIn,

  /// « Reprendre mon Premium » (case 44).
  takeBack,
}

class PremiumNoticeReply {
  final String message;
  final List<NoticeAction> actions;

  /// Case 47 on an invisible account: the three identity buttons and « Plus tard ».
  final bool identityScreen;

  /// The trackers over the free limit are locked, not erased: the choice of the open ones opens.
  final bool chooseOpenTrackers;

  /// The product event (spec, « Mesure »).
  final String event;

  const PremiumNoticeReply({required this.message, this.actions = const [], this.identityScreen = false, this.chooseOpenTrackers = false, required this.event});

  /// The texts of these messages (every language has them, see the test).
  static const textKeys = [
    'notice.moved.invisible', 'notice.moved.toInvisible', 'notice.moved.toAttached', 'premium.moved',
    'premium.takeBack.fallback.apple', 'premium.takeBack.fallback.google',
    'notice.ended', 'notice.ended.refunded', 'notice.ended.invisible', 'notice.ended.offer',
    'notice.taken.apple', 'notice.taken.google',
  ];
}

Map<String, dynamic> _data(Map<String, dynamic> notice) => notice['data'] is Map ? Map<String, dynamic>.from(notice['data'] as Map) : const {};

DateTime? _at(Object? v) => v is String ? DateTime.tryParse(v)?.toLocal() : null;

/// The message of [notice], or null when it is not one of these. [date]: a
/// day in words (« 3 mars », « 3 mars 2028 »); [offerDeadline]: the date an
/// offer of trackers still open ends (case 39), from `GET /api/purchase/offer`.
PremiumNoticeReply? premiumNoticeReply(
  Map<String, dynamic> notice, {
  required bool invisible,
  required String Function(String key) t,
  required String Function(DateTime day) date,
  String? offerDeadline,
}) {
  final data = _data(notice);
  final store = data['store'] == 'google' ? 'google' : 'apple';
  switch (notice['kind']) {
    case 'premium_moved':
      if (invisible) {
        // Case 43, and where it went.
        final toAccount = data['to'] == 'attached';
        return PremiumNoticeReply(
          message: '${t('notice.moved.invisible')} ${t(toAccount ? 'notice.moved.toAttached' : 'notice.moved.toInvisible')}',
          actions: [toAccount ? NoticeAction.signIn : NoticeAction.create],
          chooseOpenTrackers: true,
          event: 'premium.moved',
        );
      }
      // Case 44: the button only for the account that bought it itself.
      final canTakeBack = data['canTakeBack'] == true;
      return PremiumNoticeReply(
        message: canTakeBack ? t('premium.moved') : '${t('premium.moved')} ${t('premium.takeBack.fallback.$store')}',
        actions: canTakeBack ? const [NoticeAction.takeBack] : const [],
        chooseOpenTrackers: true,
        event: 'premium.moved',
      );
    case 'premium_ended':
      final at = _at(data['at']);
      final parts = [
        data['refunded'] == true ? t('notice.ended.refunded') : t('notice.ended').replaceAll('{date}', at == null ? '…' : date(at)),
        if (invisible) t('notice.ended.invisible'),
        if (invisible && _at(offerDeadline) != null) t('notice.ended.offer').replaceAll('{date}', date(_at(offerDeadline)!)),
      ];
      return PremiumNoticeReply(message: parts.join(' '), identityScreen: invisible, chooseOpenTrackers: true, event: 'premium.ended');
    case 'purchase_taken':
      // Case 40.
      return PremiumNoticeReply(message: t('notice.taken.$store'), actions: const [NoticeAction.create], event: 'premium.purchase_taken');
    default:
      return null;
  }
}
