/// Monthly Capacity (Min) for one month:
///
///   Manpower/Line × Working Hours/Day × 60 × Sewing Line × Working Days
///   × Line Efficiency Target %
///
/// [lineEfficiencyPct] is entered as a percentage (e.g. 65 for 65%).
double calculateMonthlyCapacityMin({
  required num manpowerPerLine,
  required num workingHoursDay,
  required num sewingLines,
  required num workingDays,
  required num lineEfficiencyPct,
}) {
  return (manpowerPerLine * workingHoursDay * 60 * sewingLines * workingDays) *
      (lineEfficiencyPct / 100);
}
