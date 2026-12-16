import '../models/challan_record_model.dart';

const List<ChallanRecord> mockChallanRecords = [
  ChallanRecord(
    challanNumber: 'CH250857',
    sizeQty: [ChallanQty(1200, 300), ChallanQty(2000, 500), ChallanQty(1200, 300), ChallanQty(2000, 500)],
    fileExtension: 'pdf',
  ),
  ChallanRecord(
    challanNumber: 'CH250858',
    sizeQty: [ChallanQty(1300, 350), ChallanQty(1500, 450), ChallanQty(1300, 350), ChallanQty(1500, 450)],
    fileExtension: 'docx',
  ),
  ChallanRecord(
    challanNumber: 'CH250859',
    sizeQty: [ChallanQty(1400, 400), ChallanQty(1900, 650), ChallanQty(1400, 400), ChallanQty(1900, 650)],
    fileExtension: 'xlsx',
  ),
  ChallanRecord(
    challanNumber: 'CH250860',
    sizeQty: [ChallanQty(1500, 450), ChallanQty(2000, 700), ChallanQty(1500, 450), ChallanQty(2000, 700)],
    fileExtension: 'pptx',
  ),
  ChallanRecord(
    challanNumber: 'CH250861',
    sizeQty: [ChallanQty(1600, 500), ChallanQty(1700, 550), ChallanQty(1600, 500), ChallanQty(1700, 550)],
    fileExtension: 'csv',
  ),
  ChallanRecord(
    challanNumber: 'CH250862',
    sizeQty: [ChallanQty(1700, 550), ChallanQty(2000, 700), ChallanQty(1700, 550), ChallanQty(2000, 700)],
    fileExtension: 'xml',
  ),
  ChallanRecord(
    challanNumber: 'CH250863',
    sizeQty: [ChallanQty(1800, 600), ChallanQty(1500, 450), ChallanQty(1800, 600), ChallanQty(1500, 450)],
    fileExtension: 'json',
  ),
  ChallanRecord(
    challanNumber: 'CH250864',
    sizeQty: [ChallanQty(1900, 650), ChallanQty(1400, 400), ChallanQty(1900, 650), ChallanQty(1400, 400)],
    fileExtension: 'txt',
  ),
  ChallanRecord(
    challanNumber: 'CH250865',
    sizeQty: [ChallanQty(2000, 700), ChallanQty(1200, 300), ChallanQty(2000, 700), ChallanQty(1200, 300)],
    fileExtension: 'yaml',
  ),
];

/// Column totals shown in the table's footer row — same value for both the
/// Delivery and Receive groups, matching the source design.
const List<ChallanQty> mockChallanTotals = [
  ChallanQty(45000, 300),
  ChallanQty(20000, 300),
  ChallanQty(51000, 300),
  ChallanQty(45000, 300),
];
