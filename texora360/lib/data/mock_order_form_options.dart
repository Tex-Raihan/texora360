/// Shared dropdown option lists for the "New Order" / "Repeat Order" / "Dev
/// to convert costing" / "Add PO" forms — the same Buyer/Factory/Planned
/// Line pickers appear on all four, so they share one source here instead
/// of each page carrying its own copy.
const List<String> mockOrderFormBuyers = ['RedTape', 'BlueTape', 'Zara', 'H&M'];
const List<String> mockOrderFormBrands = ['RTS', 'BWS', 'GFS', 'YSS'];
const List<String> mockOrderFormFactories = ['Factory A', 'Factory B', 'Factory C'];
const List<String> mockOrderFormPlannedLines = ['Line 1', 'Line 2', 'Line 3'];

/// Order IDs for the "Repeat Order" and "Add PO" pages' Order ID picker.
const List<String> mockOrderIds = ['G26-13', 'G26-14', 'G26-15'];

/// DN IDs for the "Dev to convert costing" page's DN ID picker.
const List<String> mockConvertCostingDnIds = ['DN-2601', 'DN-2602', 'DN-2603'];

/// Shipping destinations and color names for [AddPoSection]'s per-PO
/// "Destination" field and per-row "Color" picker.
const List<String> mockPoDestinations = ['USA', 'UK', 'Germany', 'Canada'];
const List<String> mockPoColors = ['Black', 'White', 'Navy', 'Red', 'Grey'];

/// Departments and sizes for the "Add PO" page's PO Breakdown bar.
const List<String> mockPoDepartments = ['MEN', 'LADIES', 'BOYS', 'GIRLS', 'KIDS / CHILDREN', 'BABY / INFANT', 'ADULT / UNISEX'];
const List<String> mockPoBreakdownSizes = ['XS', 'S', 'M', 'L', 'XL'];

/// Reference palette shown by the "SEE COLOR" button on the PO Breakdown
/// bar's "Color" field — a manageable list of named colors (rename/delete).
const List<String> mockColorPalette = [
  'Red',
  'Pink',
  'Brown',
  'Cyan',
  'Magenta',
  'Teal',
  'Lavender',
  'Coral',
  'Beige',
  'Gray',
];
