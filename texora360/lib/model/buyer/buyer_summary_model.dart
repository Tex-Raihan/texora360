import 'buyer_json_helpers.dart';
import 'buyer_size_list_model.dart';

/// The lightweight shape for the buyer index/list page — mirrors
/// backend2/dto/buyer.go's BuyerSummaryDTO. Use this for the buyer list
/// grid/table; load a full Buyer only when opening the edit screen.
class BuyerSummary {
  final int id;

  /// Optimistic-concurrency version as loaded; send it back with an edit or
  /// delete so a change someone else saved meanwhile is detected.
  final int version;
  final String buyerName;
  final String contactPersonName;
  final String buyerGroup;
  final String country;
  final String region;
  final String email;
  final String phoneNumber;
  final String brand;
  // Brands: a buyer can have several named brands (BuyerBrand) — this is
  // what the New Order form's Brand dropdown should offer as choices, not
  // [brand] (the single Buyer.Brand field).
  final List<String> brands;
  // BrandOptions: the same brands with their row ids, so the order forms
  // can send the picked brand's brandId (see [brandIdFor]).
  final List<BuyerBrandOption> brandOptions;
  // ShippingDestinations: a buyer can have several shipping destinations
  // (BuyerShippingDestination.destinationCountry) — this is what the New
  // Order form's Add PO card's Destination dropdown offers as choices.
  final List<String> shippingDestinations;
  // Departments: the distinct departments the buyer's Size List rows are
  // filed under (BuyerSizeList.department) — this is what the New Order
  // form's Department dropdown offers as choices.
  final List<String> departments;
  // SizeList: the buyer's distinct Size List rows (department /
  // productCategory / sizeType only — the other BuyerSizeList fields come
  // back unset here). The New Order form reads productCategory off the
  // rows of the picked department for its Product Category dropdown, and
  // sizeType ('Alpha'/'Numeric'/'All') to decide which halves of the size
  // popup to offer.
  final List<BuyerSizeList> sizeList;

  /// Status code (10_buyer_draft / 11_buyer_add / 12_buyer_inactive) and
  /// its label.
  final String status;
  final String statusLabel;

  /// Selectable: Active and set up, so an order may be booked against it.
  final bool selectable;

  const BuyerSummary({
    required this.id,
    this.version = 1,
    this.buyerName = '',
    this.contactPersonName = '',
    this.buyerGroup = '',
    this.country = '',
    this.region = '',
    this.email = '',
    this.phoneNumber = '',
    this.brand = '',
    this.brands = const [],
    this.brandOptions = const [],
    this.shippingDestinations = const [],
    this.departments = const [],
    this.sizeList = const [],
    this.status = '',
    this.statusLabel = '',
    this.selectable = false,
  });

  factory BuyerSummary.fromJson(Map<String, dynamic> json) => BuyerSummary(
        id: buyerIntFrom(json['id']),
        version: buyerIntFrom(json['version']) < 1 ? 1 : buyerIntFrom(json['version']),
        buyerName: json['buyerName'] as String? ?? '',
        contactPersonName: json['contactPersonName'] as String? ?? '',
        buyerGroup: json['buyerGroup'] as String? ?? '',
        country: json['country'] as String? ?? '',
        region: json['region'] as String? ?? '',
        email: json['email'] as String? ?? '',
        phoneNumber: json['phoneNumber'] as String? ?? '',
        brand: json['brand'] as String? ?? '',
        brands: (json['brands'] as List?)?.map((e) => e.toString()).toList() ??
            const [],
        brandOptions:
            (json['brandOptions'] as List?)
                ?.whereType<Map<String, dynamic>>()
                .map(BuyerBrandOption.fromJson)
                .toList() ??
                const [],
        shippingDestinations:
            (json['shippingDestinations'] as List?)
                ?.map((e) => e.toString())
                .toList() ??
                const [],
        departments:
            (json['departments'] as List?)
                ?.map((e) => e.toString())
                .toList() ??
                const [],
        sizeList:
            (json['sizeList'] as List?)
                ?.whereType<Map<String, dynamic>>()
                .map(BuyerSizeList.fromJson)
                .toList() ??
                const [],
        status: json['status'] as String? ?? '',
        statusLabel: json['statusLabel'] as String? ?? '',
        selectable: json['selectable'] as bool? ?? false,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'buyerName': buyerName,
        'contactPersonName': contactPersonName,
        'buyerGroup': buyerGroup,
        'country': country,
        'region': region,
        'email': email,
        'phoneNumber': phoneNumber,
        'brand': brand,
        'brands': brands,
        'brandOptions': brandOptions.map((b) => b.toJson()).toList(),
        'shippingDestinations': shippingDestinations,
        'departments': departments,
        'sizeList': sizeList.map((row) => row.toJson()).toList(),
        'status': status,
        'statusLabel': statusLabel,
        'selectable': selectable,
      };

  /// The id of this buyer's brand named [name] (case and surrounding spaces
  /// ignored), or null when it isn't one of its brands.
  int? brandIdFor(String? name) {
    final want = name?.trim().toLowerCase() ?? '';
    if (want.isEmpty) return null;
    for (final b in brandOptions) {
      if (b.name.trim().toLowerCase() == want) return b.id;
    }
    return null;
  }
}

/// One of a buyer's brands: its row id (stable across buyer saves) and
/// name. Mirrors backend2/dto/buyer.go's BuyerBrandOptionDTO.
class BuyerBrandOption {
  final int id;
  final String name;

  const BuyerBrandOption({required this.id, required this.name});

  factory BuyerBrandOption.fromJson(Map<String, dynamic> json) =>
      BuyerBrandOption(
        id: buyerIntFrom(json['id']),
        name: json['name'] as String? ?? '',
      );

  Map<String, dynamic> toJson() => {'id': id, 'name': name};
}
