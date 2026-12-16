import '../models/learning_efficiency_model.dart';

const List<LearningEfficiencyRow> mockLearningEfficiencyRows = [
  LearningEfficiencyRow(day: 1, days: 1.00, targetEffPercent: 40.00, productionPerDay: 795.00, setUpLossHour: 2.23, utilizedHour: 7.74),
  LearningEfficiencyRow(day: 2, days: 1.50, targetEffPercent: 30.00, productionPerDay: 600.00, setUpLossHour: 1.90, utilizedHour: 6.50),
  LearningEfficiencyRow(day: 3, days: 2.00, targetEffPercent: 25.00, productionPerDay: 500.00, setUpLossHour: 1.75, utilizedHour: 5.85),
  LearningEfficiencyRow(day: 4, days: 2.50, targetEffPercent: 20.00, productionPerDay: 400.00, setUpLossHour: 1.60, utilizedHour: 5.20),
  LearningEfficiencyRow(day: 5, days: 3.00, targetEffPercent: 15.00, productionPerDay: 300.00, setUpLossHour: 1.50, utilizedHour: 4.60),
  LearningEfficiencyRow(day: 6, days: 3.50, targetEffPercent: 10.00, productionPerDay: 200.00, setUpLossHour: 1.40, utilizedHour: 4.00),
  LearningEfficiencyRow(day: 7, days: 4.00, targetEffPercent: 8.00, productionPerDay: 150.00, setUpLossHour: 1.30, utilizedHour: 3.50),
  LearningEfficiencyRow(day: 8, days: 4.50, targetEffPercent: 6.00, productionPerDay: 100.00, setUpLossHour: 1.20, utilizedHour: 3.00),
  LearningEfficiencyRow(day: 9, days: 5.00, targetEffPercent: 5.00, productionPerDay: 75.00, setUpLossHour: 1.10, utilizedHour: 2.50),
  LearningEfficiencyRow(day: 10, days: 5.50, targetEffPercent: 4.00, productionPerDay: 50.00, setUpLossHour: 1.00, utilizedHour: 2.00),
];

const LearningEfficiencyRow mockLearningEfficiencyTotal = LearningEfficiencyRow(
  days: 32.50,
  targetEffPercent: 66.52,
  productionPerDay: 30000.00,
  setUpLossHour: 3.83,
  utilizedHour: 293.14,
  isTotal: true,
);