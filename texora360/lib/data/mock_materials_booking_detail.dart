import 'mock_materials_booking.dart';


class BookingWorkflowStep {
  final String title;
  final String actorName;
  final String timestamp;
  final bool isActive;
  final bool isCompleted;

  const BookingWorkflowStep({
    required this.title,
    required this.actorName,
    required this.timestamp,
    this.isActive = false,
    this.isCompleted = false,
  });
}

class BookingBreakdownRow {
  String style;
  String csNumber;
  String usnNumber;
  String itemName;
  String poNo;
  String color;
  String size;
  int orderQty;
  double consumption;
  double wastagePercent;
  int requiredQty;
  int bookingQty;
  double unitPrice;
  String deliveryDate;
  final String unit;

  BookingBreakdownRow({
    this.style = '',
    this.csNumber = '',
    this.usnNumber = '',
    this.itemName = '',
    this.poNo = '',
    this.color = 'All',
    this.size = 'All',
    this.orderQty = 0,
    this.consumption = 0,
    this.wastagePercent = 0,
    this.requiredQty = 0,
    this.bookingQty = 0,
    this.unitPrice = 0,
    this.deliveryDate = '',
    this.unit = 'PCs',
  });

  int get balanceQty =>
      (requiredQty - bookingQty) < 0 ? 0 : (requiredQty - bookingQty);

  double get totalValue => bookingQty * unitPrice;

  BookingBreakdownRow copy() => BookingBreakdownRow(
        style: style,
        csNumber: csNumber,
        usnNumber: usnNumber,
        itemName: itemName,
        poNo: poNo,
        color: color,
        size: size,
        orderQty: orderQty,
        consumption: consumption,
        wastagePercent: wastagePercent,
        requiredQty: requiredQty,
        bookingQty: bookingQty,
        unitPrice: unitPrice,
        deliveryDate: deliveryDate,
        unit: unit,
      );
}

/// Complete form + breakdown payload for [CreateBookingPage] and
/// [CreateBulkBookingPage].
class MaterialsBookingDetail {
  final String? bookingId;
  final bool isBooked;
  final String supplier;
  final String buyer;
  final String styleNo;
  final String csNumber;
  final String usn;
  final String category;
  final String itemName;
  final String itemDescription;
  final String paymentTerm;
  final String deliveryLocation;
  final String partialDelivery;
  final String deliveryDate;
  final String transportMode;
  final List<BookingWorkflowStep> steps;
  final List<BookingBreakdownRow> breakdownRows;

  const MaterialsBookingDetail({
    this.bookingId,
    this.isBooked = false,
    required this.supplier,
    required this.buyer,
    required this.styleNo,
    required this.csNumber,
    required this.usn,
    required this.category,
    required this.itemName,
    required this.itemDescription,
    required this.paymentTerm,
    required this.deliveryLocation,
    required this.partialDelivery,
    required this.deliveryDate,
    required this.transportMode,
    required this.steps,
    required this.breakdownRows,
  });
}

/// Mock data and dropdown options for Create Booking & Create Bulk Booking.
class MockMaterialsBookingDetailData {
  const MockMaterialsBookingDetailData._();

  static const List<String> suppliers = [
    'Etasia Interlinings Ltd.',
    'Textile Solutions Inc.',
    'Fashion Fabrics Co.',
    'Eco Fabrics LLC',
    'Innovative Textiles Co.',
  ];

  static const List<String> buyers = [
    'American Eagle',
    'H&M',
    'Zara',
    'Uniqlo',
    'Mango',
    'Gap',
  ];

  static const List<String> styles = [
    'AFG-LW CK86',
    'AFG-LW CK87',
    'AFG-LW CK88',
    'AFG-LW CK89',
    'AFG-LW CK90',
    'AFG-LW CK91',
    'AFG-LW CK92',
    'AFG-LW CK93',
    'AFG-LW CK94',
    'H83003',
    'H93003',
    'H83004',
    'H83005',
  ];

  static const List<String> csNumbers = [
    'G26-011',
    'G26-012',
    'G26-013',
    'G26-014',
    'G26-015',
    'G26-016',
    'G26-017',
    'G26-018',
    'G26-019',
    'G26-101',
  ];

  static const List<String> usns = [
    'F591-ERYYT6',
    'F592-ERYYT7',
    'F593-ERYYT8',
    'F594-ERYYT9',
    'F595-ERYYT0',
    'F596-ERYYT1',
    'F597-ERYYT2',
    'F598-ERYYT3',
  ];

  static const List<String> categories = [
    'Fabric',
    'Stitching Trims',
    'Finishing & Packing Trims',
  ];

  static const List<String> itemNames = [
    'Shell Fabric',
    'Cotton Blend',
    'Denim Fabric',
    'Polyester Blend',
    'Linen Fabric',
  ];

  static const List<String> paymentTerms = [
    'LC 90 days',
    'LC 60 days',
    'LC at Sight',
    'TT Advance',
  ];

  static const List<String> deliveryLocations = [
    'GEAL',
    'PABL',
    'KTL',
    'DBL',
  ];

  static const List<String> partialDeliveries = [
    'Not allowed',
    'Allowed',
  ];

  static const List<String> transportModes = [
    'Sea Freight',
    'Air Freight',
    'Road Transport',
    'Courier',
  ];

  static const List<String> poNumbers = [
    'PO-3016-001',
    'PO-3016-002',
    'PO-3016-003',
    'PO-3016-004',
    'PO-3016-005',
    'PO-3016-006',
    'PO-3016-007',
    'PO-3016-008',
    'PO-3016-009',
    'PO-3016-010',
  ];

  static const List<String> colors = ['All', 'Black', 'Navy', 'White', 'Grey'];

  static const List<String> sizes = ['All', 'S', 'M', 'L', 'XL', 'XXL'];

  static const List<BookingWorkflowStep> defaultSteps = [
    BookingWorkflowStep(
      title: 'Draft',
      actorName: 'Taslima Shila',
      timestamp: '15 Oct 2026, 03:38 PM',
      isActive: true,
    ),
    BookingWorkflowStep(
      title: 'Submitted to Supplier',
      actorName: 'Taslima Shila',
      timestamp: '15 Oct 2026, 03:38 PM',
    ),
    BookingWorkflowStep(
      title: 'PI Received',
      actorName: 'Taslima Shila',
      timestamp: '15 Oct 2026, 03:38 PM',
    ),
    BookingWorkflowStep(
      title: 'PI Submit',
      actorName: 'Taslima Shila',
      timestamp: '15 Oct 2026, 03:38 PM',
    ),
  ];

  static MaterialsBookingDetail forCsNumber(
    String csNumber, {
    String? usn,
  }) {
    final trimmedCs = csNumber.trim();
    final matched = MockMaterialsBookingData.rows.where(
      (r) => r.csNumber.toLowerCase() == trimmedCs.toLowerCase(),
    );
    final row = matched.isNotEmpty ? matched.first : null;

    final resolvedBuyer = row?.buyer ?? 'American Eagle';
    final resolvedStyle = row?.style ?? 'AFG-LW CK86';
    final resolvedCs = trimmedCs.isNotEmpty ? trimmedCs : 'G26-101';
    final resolvedUsn = (usn != null && usn.trim().isNotEmpty)
        ? usn.trim()
        : (row?.usnNumber ?? 'F591-ERYYT6');
    final resolvedItem = row?.itemName ?? 'Shell Fabric';
    final resolvedSupplier =
        (row != null && row.approvedSupplier != '02')
            ? row.approvedSupplier
            : 'Etasia Interlinings Ltd.';
    final isBooked = row?.status == MaterialsBookingStatus.booked || row?.status == MaterialsBookingStatus.waitingSupplier;
    final steps = isBooked
        ? const [
            BookingWorkflowStep(
              title: 'Draft',
              actorName: 'Taslima Shila',
              timestamp: '15 Oct 2026, 03:38 PM',
              isCompleted: true,
            ),
            BookingWorkflowStep(
              title: 'Submitted to Supplier',
              actorName: 'Taslima Shila',
              timestamp: '15 Oct 2026, 03:38 PM',
              isActive: true,
            ),
            BookingWorkflowStep(
              title: 'PI Received',
              actorName: 'Taslima Shila',
              timestamp: '15 Oct 2026, 03:38 PM',
            ),
            BookingWorkflowStep(
              title: 'PI Submit',
              actorName: 'Taslima Shila',
              timestamp: '15 Oct 2026, 03:38 PM',
            ),
          ]
        : defaultSteps;

    return MaterialsBookingDetail(
      bookingId: isBooked ? row?.bookingId : null,
      isBooked: isBooked,
      supplier: resolvedSupplier,
      buyer: resolvedBuyer,
      styleNo: resolvedStyle,
      csNumber: resolvedCs,
      usn: resolvedUsn,
      category: 'Fabric',
      itemName: resolvedItem,
      itemDescription: '80% Polyester, 20% Cotton',
      paymentTerm: 'LC 90 days',
      deliveryLocation: 'GEAL',
      partialDelivery: 'Not allowed',
      deliveryDate: '',
      transportMode: '',
      steps: steps,
      breakdownRows: _preloadedRows(
        style: resolvedStyle,
        csNumber: resolvedCs,
        usnNumber: resolvedUsn,
        itemName: resolvedItem,
      ),
    );
  }

  static MaterialsBookingDetail emptyBulk() {
    return MaterialsBookingDetail(
      supplier: '',
      buyer: '',
      styleNo: '',
      csNumber: '',
      usn: '',
      category: '',
      itemName: '',
      itemDescription: '',
      paymentTerm: 'LC 90 days',
      deliveryLocation: 'GEAL',
      partialDelivery: 'Not allowed',
      deliveryDate: '',
      transportMode: '',
      steps: defaultSteps,
      breakdownRows: List<BookingBreakdownRow>.generate(
        10,
        (_) => BookingBreakdownRow(),
      ),
    );
  }

  static List<BookingBreakdownRow> _preloadedRows({
    required String style,
    required String csNumber,
    required String usnNumber,
    required String itemName,
  }) {
    final specs = <(String, int, double, double, int, int, double)>[
      ('PO-3016-001', 5000, 2.0, 1.0, 10100, 8100, 0.0197),
      ('PO-3016-002', 10000, 5.0, 0.5, 5000, 4500, 0.0250),
      ('PO-3016-003', 3000, 1.5, 2.0, 1000, 800, 0.0450),
      ('PO-3016-004', 15000, 10.0, 1.5, 15000, 13500, 0.0125),
      ('PO-3016-005', 8000, 4.0, 1.8, 6400, 5600, 0.0300),
      ('PO-3016-006', 20000, 15.0, 0.3, 6000, 5400, 0.0200),
      ('PO-3016-007', 12000, 9.0, 1.2, 9600, 8000, 0.0350),
      ('PO-3016-008', 5000, 2.5, 2.5, 2500, 2000, 0.0400),
      ('PO-3016-009', 7500, 3.75, 3.0, 4500, 4000, 0.0550),
      ('PO-3016-010', 30000, 20.0, 0.8, 24000, 21000, 0.0150),
    ];

    return [
      for (final s in specs)
        BookingBreakdownRow(
          style: style,
          csNumber: csNumber,
          usnNumber: usnNumber,
          itemName: itemName,
          poNo: s.$1,
          color: 'All',
          size: 'All',
          orderQty: s.$2,
          consumption: s.$3,
          wastagePercent: s.$4,
          requiredQty: s.$5,
          bookingQty: s.$6,
          unitPrice: s.$7,
          deliveryDate: '15 Dec, 2026',
        ),
    ];
  }
}
