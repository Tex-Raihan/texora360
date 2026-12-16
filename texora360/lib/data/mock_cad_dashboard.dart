/// Mock data for Consumption Control → CAD Dashboard (CCT Dashboard).
///
/// Open Tasks reads the API; the cards that still show sample rows keep
/// their data here.
library;

class CadKpiStat {
  final String label;
  final String value;

  const CadKpiStat({required this.label, required this.value});
}

class CadConversationItem {
  final String sender;
  final String role;
  final String message;
  final String timeAgo;
  final bool unread;
  final String initials;

  const CadConversationItem({
    required this.sender,
    required this.role,
    required this.message,
    required this.timeAgo,
    this.unread = false,
    required this.initials,
  });
}

class CadLiveCuttingAlertRow {
  final String order;
  final String style;
  final String itemName;
  final String approved;
  final String liveActual;
  final String variance;
  final bool variancePositive;
  final String cutSoFar;
  final String alertedTo;
  final String since;

  const CadLiveCuttingAlertRow({
    required this.order,
    required this.style,
    required this.itemName,
    required this.approved,
    required this.liveActual,
    required this.variance,
    this.variancePositive = true,
    required this.cutSoFar,
    required this.alertedTo,
    required this.since,
  });
}

class CadFactoryPlanningRow {
  final String ref;
  final String style;
  final String itemName;
  final String assignedTo;
  final String neededBy;
  final String status;

  const CadFactoryPlanningRow({
    required this.ref,
    required this.style,
    required this.itemName,
    required this.assignedTo,
    required this.neededBy,
    required this.status,
  });
}

class CadConsumptionStageRow {
  final String order;
  final String material;
  final String costed;
  final String cctApproved;
  final String savingAtApproval;
  final String actualUsed;
  final String varianceVsApproved;
  final bool isOverApproved;
  final String markerEff;
  final String rootCause;

  const CadConsumptionStageRow({
    required this.order,
    required this.material,
    required this.costed,
    required this.cctApproved,
    required this.savingAtApproval,
    required this.actualUsed,
    required this.varianceVsApproved,
    this.isOverApproved = true,
    required this.markerEff,
    required this.rootCause,
  });
}

class MockCadDashboardData {
  MockCadDashboardData._();

  static const factoryOptions = [
    'All Factories',
    'GEAL - Unit 1',
    'GEAL - Unit 2',
    'Texora Knitwear',
  ];

  static const buyerOptions = [
    'All Buyers',
    'American Eagle',
    'Hollister',
    'Abercrombie',
    'Gap',
    'Old Navy',
    'Express',
    'Forever 21',
    'Zara',
    'Mango',
    'Uniqlo',
    'H&M',
  ];

  static const dateYearOptions = [
    'All Dates',
    'This Week',
    'This Month',
    'Q4 2026',
    '2026',
  ];

  static const kpiStats = <CadKpiStat>[
    CadKpiStat(label: 'Pending approvals', value: '18'),
    CadKpiStat(label: 'Avg approval turnaround', value: '1.6 d'),
    CadKpiStat(label: 'Consumption accuracy', value: '98.1%'),
    CadKpiStat(label: 'Incidents', value: '2'),
    CadKpiStat(label: 'Live over-consumption', value: '3'),
    CadKpiStat(label: 'Avg marker efficiency', value: '84.6%'),
  ];

  static const conversations = <CadConversationItem>[
    CadConversationItem(
      sender: 'Mr. Hossain',
      role: 'Audit',
      message: 'Reference site about Lorem Ipsum, giving information...',
      timeAgo: '2 m',
      unread: true,
      initials: 'MH',
    ),
    CadConversationItem(
      sender: 'Mr. Smith',
      role: 'Finance',
      message: 'Detailed analysis of budget allocations for Q1, focusin...',
      timeAgo: '2 m',
      initials: 'MS',
    ),
    CadConversationItem(
      sender: 'Dr. Patel',
      role: 'Research',
      message: 'Study on the latest breakthroughs in renewable energ...',
      timeAgo: '2 m',
      initials: 'DP',
    ),
    CadConversationItem(
      sender: 'Mr. Johnson',
      role: 'Marketing',
      message: 'Insights into consumer behavior trends during the pan...',
      timeAgo: '2 m',
      initials: 'MJ',
    ),
    CadConversationItem(
      sender: 'Ms. Lee',
      role: 'Development',
      message: 'Overview of Agile methodologies in software develop...',
      timeAgo: '2 m',
      initials: 'ML',
    ),
    CadConversationItem(
      sender: 'Ms. Lee',
      role: 'Development',
      message: 'Overview of Agile methodologies in software develop...',
      timeAgo: '2 m',
      initials: 'ML',
    ),
    CadConversationItem(
      sender: 'Mr. Smith',
      role: 'Design',
      message: 'Principles of UX design and user-centered approache...',
      timeAgo: '3 m',
      initials: 'MS',
    ),
    CadConversationItem(
      sender: 'Dr. Patel',
      role: 'Marketing',
      message: 'Strategies for effective digital marketing campaigns',
      timeAgo: '1 m',
      initials: 'DP',
    ),
    CadConversationItem(
      sender: 'Ms. Johnson',
      role: 'Product Management',
      message: 'Key metrics for product performance and growth.',
      timeAgo: '4 m',
      initials: 'MJ',
    ),
    CadConversationItem(
      sender: 'Mr. Thompson',
      role: 'Quality Assurance',
      message: 'Best practices for automated testing in software deve...',
      timeAgo: '5 m',
      initials: 'MT',
    ),
  ];

  static const liveCuttingAlerts = <CadLiveCuttingAlertRow>[
    CadLiveCuttingAlertRow(
      order: 'PO-PR-2204',
      style: 'AFD-LW-CK92',
      itemName: 'Fleece 300gsm',
      approved: '0.512 kg',
      liveActual: '0.534 kg',
      variance: '+4.3%',
      cutSoFar: '12,400 / 30,000',
      alertedTo: 'Nasrin A., Matlub, Tania',
      since: '48 min',
    ),
    CadLiveCuttingAlertRow(
      order: 'PO-PR-2205',
      style: 'AFD-LW-CK93',
      itemName: 'Fleece 320gsm',
      approved: '0.525 kg',
      liveActual: '0.548 kg',
      variance: '+4.2%',
      cutSoFar: '15,000 / 32,000',
      alertedTo: 'Leila S., Omar, Rina',
      since: '49 min',
    ),
    CadLiveCuttingAlertRow(
      order: 'PO-PR-2206',
      style: 'AFD-LW-CK94',
      itemName: 'Fleece 350gsm',
      approved: '0.540 kg',
      liveActual: '0.562 kg',
      variance: '+4.1%',
      cutSoFar: '18,000 / 35,000',
      alertedTo: 'Karim N., Samira, Talia',
      since: '50 min',
    ),
    CadLiveCuttingAlertRow(
      order: 'PO-PR-2207',
      style: 'AFD-LW-CK95',
      itemName: 'Fleece 370gsm',
      approved: '0.558 kg',
      liveActual: '0.580 kg',
      variance: '+3.9%',
      cutSoFar: '20,000 / 38,000',
      alertedTo: 'Rami J., Zainab, Fariha',
      since: '52 min',
    ),
    CadLiveCuttingAlertRow(
      order: 'PO-PR-2208',
      style: 'AFD-LW-CK96',
      itemName: 'Fleece 400gsm',
      approved: '0.575 kg',
      liveActual: '0.600 kg',
      variance: '+4.3%',
      cutSoFar: '22,500 / 40,000',
      alertedTo: 'Yusuf R., Amina, Sofia',
      since: '53 min',
    ),
  ];

  static const waitingOnFactoryPlanning = <CadFactoryPlanningRow>[
    CadFactoryPlanningRow(
      ref: 'AS-0081',
      style: 'AFD-LW-CK92',
      itemName: 'Fleece 300gsm',
      assignedTo: 'Poly bag LDPE 30 micron Planning - GEAL',
      neededBy: '24 Nov',
      status: 'Assigned',
    ),
    CadFactoryPlanningRow(
      ref: 'AS-0082',
      style: 'AFD-LW-CK93',
      itemName: 'Fleece 400gsm',
      assignedTo: 'Poly bag LDPE 40 micron Planning - GEAL',
      neededBy: '25 Nov',
      status: 'Data received, CCT to check',
    ),
    CadFactoryPlanningRow(
      ref: 'AS-0083',
      style: 'AFD-LW-CK94',
      itemName: 'Fleece 500gsm',
      assignedTo: 'Poly bag LDPE 50 micron Planning - GEAL',
      neededBy: '26 Nov',
      status: 'Overdue',
    ),
    CadFactoryPlanningRow(
      ref: 'AS-0084',
      style: 'AFD-LW-CK95',
      itemName: 'Fleece 600gsm',
      assignedTo: 'Poly bag LDPE 60 micron Planning - GEAL',
      neededBy: '27 Nov',
      status: 'Assigned',
    ),
    CadFactoryPlanningRow(
      ref: 'AS-0085',
      style: 'AFD-LW-CK96',
      itemName: 'Fleece 700gsm',
      assignedTo: 'Poly bag LDPE 70 micron Planning - GEAL',
      neededBy: '28 Nov',
      status: 'Data received, CCT to check',
    ),
  ];

  static const consumptionByStage = <CadConsumptionStageRow>[
    CadConsumptionStageRow(
      order: 'PO-H&M-5521',
      material: 'S/J 180gsm',
      costed: '0.286 kg',
      cctApproved: '0.271 kg',
      savingAtApproval: '-5.2%',
      actualUsed: '0.274 kg',
      varianceVsApproved: '+1.1%',
      isOverApproved: true,
      markerEff: '85.3%',
      rootCause: 'Splice loss',
    ),
    CadConsumptionStageRow(
      order: 'PO-H&M-5522',
      material: 'S/J 180gsm',
      costed: '0.290 kg',
      cctApproved: '0.275 kg',
      savingAtApproval: '-5.2%',
      actualUsed: '0.279 kg',
      varianceVsApproved: '-0.4%',
      isOverApproved: false,
      markerEff: '87.0%',
      rootCause: 'Splice loss',
    ),
    CadConsumptionStageRow(
      order: 'PO-H&M-5523',
      material: 'S/J 200gsm',
      costed: '0.295 kg',
      cctApproved: '0.280 kg',
      savingAtApproval: '-5.1%',
      actualUsed: '0.283 kg',
      varianceVsApproved: '+1.1%',
      isOverApproved: true,
      markerEff: '88.1%',
      rootCause: 'Splice loss',
    ),
    CadConsumptionStageRow(
      order: 'PO-H&M-5524',
      material: 'S/J 220gsm',
      costed: '0.300 kg',
      cctApproved: '0.285 kg',
      savingAtApproval: '-5.0%',
      actualUsed: '0.287 kg',
      varianceVsApproved: '0.0%',
      isOverApproved: false,
      markerEff: '89.3%',
      rootCause: 'Splice loss',
    ),
    CadConsumptionStageRow(
      order: 'PO-H&M-5525',
      material: 'S/J 240gsm',
      costed: '0.305 kg',
      cctApproved: '0.290 kg',
      savingAtApproval: '-4.9%',
      actualUsed: '0.291 kg',
      varianceVsApproved: '+1.7%',
      isOverApproved: true,
      markerEff: '90.0%',
      rootCause: 'Splice loss',
    ),
    CadConsumptionStageRow(
      order: 'PO-H&M-5526',
      material: 'S/J 260gsm',
      costed: '0.310 kg',
      cctApproved: '0.295 kg',
      savingAtApproval: '-4.8%',
      actualUsed: '0.295 kg',
      varianceVsApproved: '+1.8%',
      isOverApproved: true,
      markerEff: '91.5%',
      rootCause: 'Splice loss',
    ),
    CadConsumptionStageRow(
      order: 'PO-H&M-5527',
      material: 'S/J 280gsm',
      costed: '0.315 kg',
      cctApproved: '0.300 kg',
      savingAtApproval: '-4.7%',
      actualUsed: '0.299 kg',
      varianceVsApproved: '+1.8%',
      isOverApproved: true,
      markerEff: '92.2%',
      rootCause: 'Splice loss',
    ),
    CadConsumptionStageRow(
      order: 'PO-H&M-5528',
      material: 'S/J 300gsm',
      costed: '0.320 kg',
      cctApproved: '0.305 kg',
      savingAtApproval: '-4.6%',
      actualUsed: '0.303 kg',
      varianceVsApproved: '+2.3%',
      isOverApproved: true,
      markerEff: '93.0%',
      rootCause: 'Splice loss',
    ),
    CadConsumptionStageRow(
      order: 'PO-H&M-5529',
      material: 'S/J 320gsm',
      costed: '0.325 kg',
      cctApproved: '0.310 kg',
      savingAtApproval: '-4.5%',
      actualUsed: '0.307 kg',
      varianceVsApproved: '+2.3%',
      isOverApproved: true,
      markerEff: '94.0%',
      rootCause: 'Splice loss',
    ),
    CadConsumptionStageRow(
      order: 'PO-H&M-5530',
      material: 'S/J 360gsm',
      costed: '0.330 kg',
      cctApproved: '0.315 kg',
      savingAtApproval: '-4.4%',
      actualUsed: '0.311 kg',
      varianceVsApproved: '+2.3%',
      isOverApproved: true,
      markerEff: '95.0%',
      rootCause: 'Splice loss',
    ),
  ];
}
