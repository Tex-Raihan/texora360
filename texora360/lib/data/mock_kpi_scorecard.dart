/// Mock data and models for Consumption Control → KPI Scorecard.
library;

class KpiScorecardStat {
  final String label;
  final String value;

  const KpiScorecardStat({required this.label, required this.value});
}

class KpiDefinitionRow {
  final String pillar;
  final String kpi;
  final String target;
  final String currentValue;
  final String status;
  final String review;

  const KpiDefinitionRow({
    required this.pillar,
    required this.kpi,
    required this.target,
    required this.currentValue,
    required this.status,
    required this.review,
  });
}

class KpiIndividualScorecardRow {
  final String user;
  final String tasksClosed;
  final String avgTurnaround;
  final String withinSla;
  final String varianceVsApproved;
  final String shortageIncidents;
  final String docsComplete;
  final String score;

  const KpiIndividualScorecardRow({
    required this.user,
    required this.tasksClosed,
    required this.avgTurnaround,
    required this.withinSla,
    required this.varianceVsApproved,
    required this.shortageIncidents,
    required this.docsComplete,
    required this.score,
  });
}

class MockKpiScorecardData {
  MockKpiScorecardData._();

  static const summaryStats = <KpiScorecardStat>[
    KpiScorecardStat(label: 'Accuracy', value: '92'),
    KpiScorecardStat(label: 'Waste prevention', value: '84'),
    KpiScorecardStat(label: 'Shortage prevention', value: '78'),
    KpiScorecardStat(label: 'Speed and discipline', value: '95'),
  ];

  static const kpiDefinitions = <KpiDefinitionRow>[
    KpiDefinitionRow(
      pillar: 'Accuracy',
      kpi: 'Consumption variance',
      target: 'Within ±1.5%; flag above 2%',
      currentValue: '+0.9%',
      status: 'On target',
      review: 'Weekly',
    ),
    KpiDefinitionRow(
      pillar: 'Accuracy',
      kpi: 'Costed vs approved gap',
      target: 'Under 4%',
      currentValue: '5.1%',
      status: 'Watch',
      review: 'Monthly',
    ),
    KpiDefinitionRow(
      pillar: 'Accuracy',
      kpi: 'Allowance utilization',
      target: '85% to 100%',
      currentValue: '91%',
      status: 'On target',
      review: 'Monthly',
    ),
    KpiDefinitionRow(
      pillar: 'Waste',
      kpi: 'Excess fabric used',
      target: 'At most 1.5%',
      currentValue: '1.9%',
      status: 'Watch',
      review: 'Weekly',
    ),
    KpiDefinitionRow(
      pillar: 'Waste',
      kpi: 'Live over-consumption orders',
      target: '0 open for more than 1 day',
      currentValue: '3',
      status: 'Off target',
      review: 'Live',
    ),
    KpiDefinitionRow(
      pillar: 'Waste',
      kpi: 'Marker efficiency',
      target: 'At least 84%',
      currentValue: '84.6%',
      status: 'On target',
      review: 'Per marker',
    ),
    KpiDefinitionRow(
      pillar: 'Waste',
      kpi: 'Approval saving',
      target: 'At least 3%',
      currentValue: '3.6%',
      status: 'On target',
      review: 'Monthly',
    ),
    KpiDefinitionRow(
      pillar: 'Waste',
      kpi: 'Fabric remnant and end-bit return',
      target: 'Under 1.2%',
      currentValue: '1.6%',
      status: 'Off target',
      review: 'Weekly',
    ),
    KpiDefinitionRow(
      pillar: 'Shortage',
      kpi: 'Shortage incidents',
      target: '0',
      currentValue: '2',
      status: 'Off target',
      review: 'Weekly',
    ),
    KpiDefinitionRow(
      pillar: 'Shortage',
      kpi: 'Cutting-stop hours (material)',
      target: '0',
      currentValue: '3.5 h',
      status: 'Off target',
      review: 'Weekly',
    ),
    KpiDefinitionRow(
      pillar: 'Shortage',
      kpi: 'Top-up booking rate',
      target: 'Under 1%',
      currentValue: '1.4%',
      status: 'Watch',
      review: 'Monthly',
    ),
    KpiDefinitionRow(
      pillar: 'Shortage',
      kpi: 'Trims and packing shortage',
      target: '0',
      currentValue: '1',
      status: 'Watch',
      review: 'Monthly',
    ),
    KpiDefinitionRow(
      pillar: 'Speed',
      kpi: 'Approval turnaround',
      target: 'At most 2 working days',
      currentValue: '1.6 d',
      status: 'On target',
      review: 'Monthly',
    ),
    KpiDefinitionRow(
      pillar: 'Speed',
      kpi: 'Live alert response time',
      target: 'At most 60 min',
      currentValue: '48 min',
      status: 'On target',
      review: 'Monthly',
    ),
    KpiDefinitionRow(
      pillar: 'Speed',
      kpi: 'Within-SLA rate',
      target: 'At least 95%',
      currentValue: '96%',
      status: 'On target',
      review: 'Monthly',
    ),
    KpiDefinitionRow(
      pillar: 'Discipline',
      kpi: 'Document completeness',
      target: '100%',
      currentValue: '100%',
      status: 'On target',
      review: 'Monthly',
    ),
    KpiDefinitionRow(
      pillar: 'Discipline',
      kpi: 'Booking before approval',
      target: '0',
      currentValue: '0',
      status: 'On target',
      review: 'Daily',
    ),
    KpiDefinitionRow(
      pillar: 'Learning',
      kpi: 'Open repeat-variance causes',
      target: '0',
      currentValue: '2',
      status: 'Watch',
      review: 'Monthly',
    ),
  ];

  static const individualScorecards = <KpiIndividualScorecardRow>[
    KpiIndividualScorecardRow(
      user: 'Nasrin A.',
      tasksClosed: '41',
      avgTurnaround: '1.4 d',
      withinSla: '98%',
      varianceVsApproved: '+0.7%',
      shortageIncidents: '0',
      docsComplete: '100%',
      score: '94',
    ),
    KpiIndividualScorecardRow(
      user: 'Jamal K.',
      tasksClosed: '35',
      avgTurnaround: '2.1 d',
      withinSla: '95%',
      varianceVsApproved: '+0.5%',
      shortageIncidents: '1',
      docsComplete: '98%',
      score: '88',
    ),
    KpiIndividualScorecardRow(
      user: 'Tina L.',
      tasksClosed: '29',
      avgTurnaround: '0.9 d',
      withinSla: '92%',
      varianceVsApproved: '+0.9%',
      shortageIncidents: '0',
      docsComplete: '97%',
      score: '90',
    ),
    KpiIndividualScorecardRow(
      user: 'Raj P.',
      tasksClosed: '50',
      avgTurnaround: '3.3 d',
      withinSla: '99%',
      varianceVsApproved: '+0.1%',
      shortageIncidents: '2',
      docsComplete: '99%',
      score: '92',
    ),
    KpiIndividualScorecardRow(
      user: 'Ella M.',
      tasksClosed: '22',
      avgTurnaround: '1.0 d',
      withinSla: '88%',
      varianceVsApproved: '+1.2%',
      shortageIncidents: '0',
      docsComplete: '95%',
      score: '85',
    ),
    KpiIndividualScorecardRow(
      user: 'Omar R.',
      tasksClosed: '37',
      avgTurnaround: '1.8 d',
      withinSla: '90%',
      varianceVsApproved: '+0.3%',
      shortageIncidents: '1',
      docsComplete: '96%',
      score: '91',
    ),
  ];

  static const scoringRules = <String>[
    'Score per KPI = 100 when on target, 50 at the amber limit, 0 at the red limit, linear between. Pillar score = weighted average of its KPIs. Overall = weighted pillars above.',
    'Any shortage incident traced to a CCT-approved consumption below actual requirement caps the Shortage pillar at 70 for that user that month. Padded allowance (utilization below 85% for three orders in a row) caps the Waste pillar at 70.',
    'Sources for the KPI choices: consumption variance and marker efficiency from garment cutting-room practice; scrap rate, yield, inventory accuracy and stockout rate from standard ERP manufacturing KPI sets. Full list in the developer specification.',
  ];
}
