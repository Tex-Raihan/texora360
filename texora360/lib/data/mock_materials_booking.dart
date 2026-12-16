/// Booking status variants shown in the Materials Booking table.
enum MaterialsBookingStatus {
  waitingForBooking,
  booked,
  waitingSupplier,
  supplierRejected,
  partiallyBooked,
}

/// Immutable row model for the Materials Booking page.
class MaterialsBookingRow {
  final String bookingId;
  final String buyer;
  final String style;
  final String csNumber;
  final String usnNumber;
  final String itemName;
  final String source;
  final String approvedSupplier;
  final String approvedPrice;
  final String requiredQty;
  final String balanceQty;
  final String balancePercent;
  final MaterialsBookingStatus status;
  final String? statusDate;


  final bool bookingIdIsGreen;
  final bool csPlainText;
  final bool usnPlainText;

  const MaterialsBookingRow({
    required this.bookingId,
    required this.buyer,
    required this.style,
    required this.csNumber,
    required this.usnNumber,
    required this.itemName,
    required this.source,
    required this.approvedSupplier,
    required this.approvedPrice,
    required this.requiredQty,
    required this.balanceQty,
    required this.balancePercent,
    required this.status,
    this.statusDate,
    this.bookingIdIsGreen = false,
    this.csPlainText = false,
    this.usnPlainText = false,
  });

  String get statusLabel {
    switch (status) {
      case MaterialsBookingStatus.waitingForBooking:
        return 'waiting for Booking';
      case MaterialsBookingStatus.booked:
        return 'Booked';
      case MaterialsBookingStatus.waitingSupplier:
        return 'waiting Supplier';
      case MaterialsBookingStatus.supplierRejected:
        return 'Supplier Rejected';
      case MaterialsBookingStatus.partiallyBooked:
        return 'Partially Booked';
    }
  }

  String get balanceDisplay => '$balanceQty | $balancePercent';
}

/// One sub-booking row displayed in the `Booked-04` Booking Info popup.
class BookedSubBookingItem {
  final String bookingId;
  final String supplierName;
  final String bookingQty;
  final String unitPrice;
  final String totalValue;
  final String deliveryDate;
  final String deliveryLocation;

  const BookedSubBookingItem({
    required this.bookingId,
    required this.supplierName,
    required this.bookingQty,
    required this.unitPrice,
    required this.totalValue,
    required this.deliveryDate,
    required this.deliveryLocation,
  });
}


class MockMaterialsBookingData {
  const MockMaterialsBookingData._();

  static const String booked04TotalQty = '60,600 PCs';
  static const String booked04TotalValue = r'$1,195.4200';

  static const List<BookedSubBookingItem> booked04Items = [
    BookedSubBookingItem(
      bookingId: 'BKN-2464317',
      supplierName: 'Textile Solutions Inc.',
      bookingQty: '8,100 PCs',
      unitPrice: r'$ 0.01970',
      totalValue: r'$ 198.9700',
      deliveryDate: '15 Dec, 2026',
      deliveryLocation: 'GEAL',
    ),
    BookedSubBookingItem(
      bookingId: 'BKN-2464320',
      supplierName: 'Tech Innovators Ltd.',
      bookingQty: '5,500 PCs',
      unitPrice: r'$ 0.04500',
      totalValue: r'$ 247.5000',
      deliveryDate: '22 Jan, 2027',
      deliveryLocation: 'GEAL',
    ),
    BookedSubBookingItem(
      bookingId: 'BKN-2464321',
      supplierName: 'Green Energy Co.',
      bookingQty: '12,300 PCs',
      unitPrice: r'$ 0.03520',
      totalValue: r'$ 433.9200',
      deliveryDate: '15 Mar, 2027',
      deliveryLocation: 'GEAL',
    ),
    BookedSubBookingItem(
      bookingId: 'BKN-2464322',
      supplierName: 'Smart Home Devices',
      bookingQty: '9,800 PCs',
      unitPrice: r'$ 0.05000',
      totalValue: r'$ 490.0000',
      deliveryDate: '10 Feb, 2027',
      deliveryLocation: 'GEAL',
    ),
    BookedSubBookingItem(
      bookingId: 'BKN-2464323',
      supplierName: 'Automotive Tech Group',
      bookingQty: '7,600 PCs',
      unitPrice: r'$ 0.02750',
      totalValue: r'$ 209.0000',
      deliveryDate: '30 Apr, 2027',
      deliveryLocation: 'GEAL',
    ),
  ];

  static final List<MaterialsBookingRow> rows = _buildRows();

  static List<MaterialsBookingRow> _buildRows() {
    const firstPage = <MaterialsBookingRow>[
      MaterialsBookingRow(
        bookingId: '-',
        buyer: 'American Eagle',
        style: 'H83003',
        csNumber: 'G26-011',
        usnNumber: 'F591-ERYYT6',
        itemName: 'Shell Fabric',
        source: 'Non-Nominated',
        approvedSupplier: '02',
        approvedPrice: r'$1.90',
        requiredQty: '5,487 PCs',
        balanceQty: '-',
        balancePercent: '12%',
        status: MaterialsBookingStatus.waitingForBooking,
      ),
      MaterialsBookingRow(
        bookingId: 'BKN-2464317',
        buyer: 'H&M',
        style: 'H93003',
        csNumber: 'G26-012',
        usnNumber: 'F592-ERYYT7',
        itemName: 'Cotton Blend',
        source: 'Nominated',
        approvedSupplier: 'Textile Solutions Inc.',
        approvedPrice: r'$2.50',
        requiredQty: '8,200 PCs',
        balanceQty: '620 PCs',
        balancePercent: '12%',
        status: MaterialsBookingStatus.booked,
        statusDate: '23 Nov, 2026',
      ),
      MaterialsBookingRow(
        bookingId: '-',
        buyer: 'Zara',
        style: 'H83004',
        csNumber: 'G26-013',
        usnNumber: 'F593-ERYYT8',
        itemName: 'Denim Fabric',
        source: 'Non-Nominated',
        approvedSupplier: 'Fashion Fabrics Co.',
        approvedPrice: r'$3.10',
        requiredQty: '10,000 PCs',
        balanceQty: '1,200 PCs',
        balancePercent: '12%',
        status: MaterialsBookingStatus.waitingForBooking,
      ),
      MaterialsBookingRow(
        bookingId: 'Booked-04',
        buyer: 'Uniqlo',
        style: 'H83005',
        csNumber: 'G26-014',
        usnNumber: 'F594-ERYYT9',
        itemName: 'Polyester Blend',
        source: 'Nominated',
        approvedSupplier: '02',
        approvedPrice: r'$1.75',
        requiredQty: '12,500 PCs',
        balanceQty: '1,000 PCs',
        balancePercent: '12%',
        status: MaterialsBookingStatus.booked,
        statusDate: '23 Nov, 2026',
        bookingIdIsGreen: true,
      ),
      MaterialsBookingRow(
        bookingId: 'BKN-2464320',
        buyer: 'Mango',
        style: 'H83006',
        csNumber: 'G26-015',
        usnNumber: 'F595-ERYYT0',
        itemName: 'Linen Fabric',
        source: 'Non-Nominated',
        approvedSupplier: 'Eco Fabrics LLC',
        approvedPrice: r'$2.80',
        requiredQty: '6,750 PCs',
        balanceQty: '430 PCs',
        balancePercent: '12%',
        status: MaterialsBookingStatus.waitingSupplier,
        csPlainText: true,
        usnPlainText: true,
      ),
      MaterialsBookingRow(
        bookingId: 'BKN-2464321',
        buyer: 'Gap',
        style: 'H83007',
        csNumber: 'G26-016',
        usnNumber: 'F596-ERYYT1',
        itemName: '10',
        source: 'Nominated',
        approvedSupplier: 'Innovative Textiles Co.',
        approvedPrice: r'$2.20',
        requiredQty: '14,000 PCs',
        balanceQty: '1,500 PCs',
        balancePercent: '12%',
        status: MaterialsBookingStatus.booked,
        statusDate: '23 Nov, 2026',
      ),
      MaterialsBookingRow(
        bookingId: 'BKN-2464322',
        buyer: 'Forever 21',
        style: 'H83008',
        csNumber: 'G26-017',
        usnNumber: 'F597-ERYYT2',
        itemName: 'Satin Fabric',
        source: 'Non-Nominated',
        approvedSupplier: 'Chic Textiles Inc.',
        approvedPrice: r'$4.00',
        requiredQty: '5,000 PCs',
        balanceQty: '1,200 PCs',
        balancePercent: '12%',
        status: MaterialsBookingStatus.waitingSupplier,
        csPlainText: true,
        usnPlainText: true,
      ),
      MaterialsBookingRow(
        bookingId: '-',
        buyer: 'ASOS',
        style: 'H83009',
        csNumber: 'G26-018',
        usnNumber: 'F598-ERYYT3',
        itemName: 'Rayon Fabric',
        source: 'Nominated',
        approvedSupplier: '02',
        approvedPrice: r'$3.50',
        requiredQty: '7,300 PCs',
        balanceQty: '-',
        balancePercent: '12%',
        status: MaterialsBookingStatus.waitingForBooking,
      ),
      MaterialsBookingRow(
        bookingId: 'BKN-2464324',
        buyer: 'Topshop',
        style: 'H83010',
        csNumber: 'G26-019',
        usnNumber: 'F599-ERYYT4',
        itemName: 'Wool Blend',
        source: 'Non-Nominated',
        approvedSupplier: 'Premium Textiles Co.',
        approvedPrice: r'$5.00',
        requiredQty: '3,600 PCs',
        balanceQty: '600 PCs',
        balancePercent: '12%',
        status: MaterialsBookingStatus.booked,
        statusDate: '23 Nov, 2026',
      ),
      MaterialsBookingRow(
        bookingId: '-',
        buyer: 'Puma',
        style: 'H83011',
        csNumber: 'G26-020',
        usnNumber: 'F500-ERYYT5',
        itemName: 'Nylon Fabric',
        source: 'Nominated',
        approvedSupplier: '02',
        approvedPrice: r'$3.80',
        requiredQty: '9,000 PCs',
        balanceQty: '-',
        balancePercent: '12%',
        status: MaterialsBookingStatus.waitingForBooking,
      ),
      MaterialsBookingRow(
        bookingId: 'BKN-2464326',
        buyer: 'Adidas',
        style: 'H83012',
        csNumber: 'G26-021',
        usnNumber: 'F501-ERYYT6',
        itemName: 'Mesh Fabric',
        source: 'Non-Nominated',
        approvedSupplier: 'Sport Textiles Ltd.',
        approvedPrice: r'$4.50',
        requiredQty: '15,000 PCs',
        balanceQty: '2,000 PCs',
        balancePercent: '12%',
        status: MaterialsBookingStatus.booked,
        statusDate: '23 Nov, 2026',
      ),
      MaterialsBookingRow(
        bookingId: '-',
        buyer: 'Reebok',
        style: 'H83013',
        csNumber: 'G26-022',
        usnNumber: 'F502-ERYYT7',
        itemName: 'Fleece Fabric',
        source: 'Nominated',
        approvedSupplier: '02',
        approvedPrice: r'$3.30',
        requiredQty: '4,500 PCs',
        balanceQty: '300 PCs',
        balancePercent: '12%',
        status: MaterialsBookingStatus.waitingForBooking,
      ),
      MaterialsBookingRow(
        bookingId: 'BKN-2464328',
        buyer: 'New Balance',
        style: 'H83014',
        csNumber: 'G26-023',
        usnNumber: 'F503-ERYYT8',
        itemName: 'Spandex Blend',
        source: 'Non-Nominated',
        approvedSupplier: 'Runway Textiles Inc.',
        approvedPrice: r'$2.90',
        requiredQty: '10,500 PCs',
        balanceQty: '1,100 PCs',
        balancePercent: '12%',
        status: MaterialsBookingStatus.booked,
        statusDate: '23 Nov, 2026',
      ),
      MaterialsBookingRow(
        bookingId: 'BKN-2464329',
        buyer: 'Nike',
        style: 'H83015',
        csNumber: 'G26-024',
        usnNumber: 'F504-ERYYT9',
        itemName: 'Bamboo Fabric',
        source: 'Nominated',
        approvedSupplier: 'Eco-Friendly Textiles Ltd.',
        approvedPrice: r'$3.70',
        requiredQty: '11,200 PCs',
        balanceQty: '900 PCs',
        balancePercent: '12%',
        status: MaterialsBookingStatus.supplierRejected,
        statusDate: '23 Nov, 2026',
      ),
      MaterialsBookingRow(
        bookingId: 'BKN-2464330',
        buyer: 'Under Armour',
        style: 'H83016',
        csNumber: 'G26-025',
        usnNumber: 'F505-ERYYT0',
        itemName: 'Thermal Fabric',
        source: 'Non-Nominated',
        approvedSupplier: 'Elite Fabrics Co.',
        approvedPrice: r'$4.20',
        requiredQty: '8,750 PCs',
        balanceQty: '1,500 PCs',
        balancePercent: '12%',
        status: MaterialsBookingStatus.supplierRejected,
        statusDate: '23 Nov, 2026',
      ),
      MaterialsBookingRow(
        bookingId: 'BKN-2464331',
        buyer: 'Lululemon',
        style: 'H83017',
        csNumber: 'G26-026',
        usnNumber: 'F506-ERYYT1',
        itemName: 'Compression Fabric',
        source: 'Nominated',
        approvedSupplier: 'Premium Fit Textiles Ltd.',
        approvedPrice: r'$3.60',
        requiredQty: '12,000 PCs',
        balanceQty: '1,800 PCs',
        balancePercent: '12%',
        status: MaterialsBookingStatus.partiallyBooked,
        statusDate: '23 Nov, 2026',
      ),
      MaterialsBookingRow(
        bookingId: '-',
        buyer: 'Lacoste',
        style: 'H83018',
        csNumber: 'G26-027',
        usnNumber: 'F507-ERYYT2',
        itemName: 'Pique Fabric',
        source: 'Non-Nominated',
        approvedSupplier: '02',
        approvedPrice: r'$5.20',
        requiredQty: '3,200 PCs',
        balanceQty: '-',
        balancePercent: '12%',
        status: MaterialsBookingStatus.waitingForBooking,
      ),
      MaterialsBookingRow(
        bookingId: '-',
        buyer: 'Tommy Hilfiger',
        style: 'H83019',
        csNumber: 'G26-028',
        usnNumber: 'F508-ERYYT3',
        itemName: 'Suedes Fabric',
        source: 'Nominated',
        approvedSupplier: '02',
        approvedPrice: r'$4.70',
        requiredQty: '9,800 PCs',
        balanceQty: '-',
        balancePercent: '12%',
        status: MaterialsBookingStatus.waitingForBooking,
      ),
      MaterialsBookingRow(
        bookingId: 'BKN-2464334',
        buyer: 'Carhartt',
        style: 'H83020',
        csNumber: 'G26-029',
        usnNumber: 'F509-ERYYT4',
        itemName: 'Canvas Fabric',
        source: 'Non-Nominated',
        approvedSupplier: 'Durable Textiles Ltd.',
        approvedPrice: r'$2.40',
        requiredQty: '5,500 PCs',
        balanceQty: '600 PCs',
        balancePercent: '12%',
        status: MaterialsBookingStatus.booked,
        statusDate: '23 Nov, 2026',
      ),
      MaterialsBookingRow(
        bookingId: '-',
        buyer: 'Columbia',
        style: 'H83021',
        csNumber: 'G26-030',
        usnNumber: 'F510-ERYYT5',
        itemName: 'Waterproof Fabric',
        source: 'Nominated',
        approvedSupplier: 'Adventure Fabrics Co.',
        approvedPrice: r'$3.90',
        requiredQty: '7,200 PCs',
        balanceQty: '-',
        balancePercent: '12%',
        status: MaterialsBookingStatus.waitingForBooking,
      ),
    ];

    final result = List<MaterialsBookingRow>.from(firstPage);
    for (int i = 20; i < 100; i++) {
      final template = firstPage[i % firstPage.length];
      result.add(
        MaterialsBookingRow(
          bookingId: template.bookingId == '-'
              ? '-'
              : template.bookingId.startsWith('Booked')
                  ? 'Booked-${(i + 1).toString().padLeft(2, '0')}'
                  : 'BKN-${2464317 + i}',
          buyer: template.buyer,
          style: 'H${83003 + i}',
          csNumber: 'G26-${(11 + i).toString().padLeft(3, '0')}',
          usnNumber: 'F${591 + i}-ERYYT${(i % 9) + 1}',
          itemName: template.itemName,
          source: template.source,
          approvedSupplier: template.approvedSupplier,
          approvedPrice: template.approvedPrice,
          requiredQty: template.requiredQty,
          balanceQty: template.balanceQty,
          balancePercent: template.balancePercent,
          status: template.status,
          statusDate: template.statusDate,
          bookingIdIsGreen: template.bookingIdIsGreen,
          csPlainText: template.csPlainText,
          usnPlainText: template.usnPlainText,
        ),
      );
    }
    return List<MaterialsBookingRow>.unmodifiable(result);
  }
}
