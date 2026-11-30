/// The invitation to create an account (chantier 9, lot 3, case 11): at
/// the first opening after the 3rd coloured day, then after the 7th. Each is
/// shown once; the server remembers the highest one shown ([shown]: 0, 3 or
/// 7), whatever the device. Both passed at once: the later one only.
int? invitationThreshold({required int coloredDays, required int shown}) {
  if (coloredDays >= 7 && shown < 7) return 7;
  if (coloredDays >= 3 && shown < 3) return 3;
  return null;
}
