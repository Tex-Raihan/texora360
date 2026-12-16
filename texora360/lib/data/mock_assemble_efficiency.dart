import '../models/assemble_efficiency_model.dart';

const List<AssembleEfficiencyRow> mockAssembleEfficiencyRows = [
  AssembleEfficiencyRow(minSmv: 0, maxSmv: 4.5, dayPercentages: [60, 60, 65, 70, 75, 75, 75, 80, 80, 85]),
  AssembleEfficiencyRow(minSmv: 4.51, maxSmv: 7.5, dayPercentages: [50, 55, 60, 70, 75, 75, 75, 80, 80, 80]),
  AssembleEfficiencyRow(minSmv: 7.51, maxSmv: 11.5, dayPercentages: [40, 50, 60, 70, 75, 75, 75, 75, 75, 75]),
  AssembleEfficiencyRow(minSmv: 15.01, maxSmv: 18.5, dayPercentages: [40, 45, 55, 65, 65, 65, 70, 70, 70, 70]),
  AssembleEfficiencyRow(minSmv: 18.51, maxSmv: 22, dayPercentages: [35, 40, 55, 60, 60, 60, 60, 65, 65, 65]),
  AssembleEfficiencyRow(minSmv: 25, maxSmv: 100, dayPercentages: [30, 40, 55, 55, 55, 55, 60, 60, 65, 65]),
];