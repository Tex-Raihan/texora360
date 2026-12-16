import 'package:flutter/foundation.dart';

import '../model/company/company_summary_model.dart';
import '../model/order_book/order_book_summary_model.dart';
import '../services/fetchapi.dart';

/// What still points at a factory, so the Factory List can refuse to delete
/// one that is allocated anywhere. Orders carry their allocated factory as a
/// short name (OrderBookSummary.factory), and a cost sheet belongs to an
/// order, so an allocated factory is reached through the order either way.
class FactoryUsage {
  /// A label per order-book row allocated to the factory — its style number
  /// where it has one.
  final List<String> orderLabels;

  /// How many cost sheets hang off those orders.
  final int costSheetCount;

  const FactoryUsage({this.orderLabels = const [], this.costSheetCount = 0});

  int get orderCount => orderLabels.length;

  bool get isInUse => orderCount > 0 || costSheetCount > 0;
}

/// Holds the company list's data — backed by backend2's /factories
/// endpoints (backend2/controllers/factory_controller.go), which only know
/// about FullName/ShortName/Address, so every other [CompanySummary] field
/// stays blank until Factory grows more columns.
class CompanyListNotifier extends ChangeNotifier {
  CompanyListNotifier({FetchApi? fetchApi})
    : _fetchApi = fetchApi ?? FetchApi();

  final FetchApi _fetchApi;

  List<CompanySummary> companies = [];
  bool isLoading = false;
  String? error;

  Future<void> fetch() async {
    isLoading = true;
    error = null;
    notifyListeners();
    try {
      final factories = await _fetchApi.fetchFactories();
      companies = factories
          .map(
            (f) => CompanySummary(
              id: f.id,
              companyName: f.fullName,
              shortName: f.shortName,
              address: f.address,
            ),
          )
          .toList();
    } catch (e) {
      error = e.toString();
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  /// The names an order may have stored for a factory — the short name the
  /// "Allocated Factory" dropdowns save, plus the full name, so rows saved
  /// with either spelling still match.
  Set<String> _namesOf(CompanySummary company) => {
    company.shortName.trim().toLowerCase(),
    company.companyName.trim().toLowerCase(),
  }..removeWhere((name) => name.isEmpty);

  /// Calls POST /factories from the "Add Company" dialog. Throws
  /// [FactoryApiException] on failure — the caller (the dialog) decides how
  /// to surface that.
  Future<void> addCompany({
    required String companyName,
    required String shortName,
    required String address,
  }) async {
    final created = await _fetchApi.createFactory(
      fullName: companyName,
      shortName: shortName,
      address: address,
    );
    companies = [
      ...companies,
      CompanySummary(
        id: created.id,
        companyName: created.fullName,
        shortName: created.shortName,
        address: created.address,
      ),
    ];
    notifyListeners();
  }

  /// Calls PATCH /factories/:id from the "Edit Company" dialog. Throws
  /// [FactoryApiException] on failure — the caller decides how to surface
  /// that.
  Future<void> updateCompany({
    required int id,
    required String companyName,
    required String shortName,
    required String address,
  }) async {
    final updated = await _fetchApi.patchFactory(id, {
      'fullName': companyName,
      'shortName': shortName,
      'address': address,
    });
    companies = [
      for (final company in companies)
        if (company.id == id)
          CompanySummary(
            id: updated.id,
            companyName: updated.fullName,
            shortName: updated.shortName,
            address: updated.address,
          )
        else
          company,
    ];
    notifyListeners();
  }

  /// Looks up everything allocated to a factory, so the caller can block a
  /// delete that would orphan an order or its cost sheet. Matches on short
  /// name first (what the "Allocated Factory" dropdowns store) and falls
  /// back to the full name, so rows saved with either spelling are found.
  /// Throws whatever the underlying calls throw — the caller must treat a
  /// failure as "unknown", never as "not in use".
  Future<FactoryUsage> fetchFactoryUsage({
    required String shortName,
    required String companyName,
  }) async {
    final names = _namesOf(
      CompanySummary(id: 0, companyName: companyName, shortName: shortName),
    );
    if (names.isEmpty) return const FactoryUsage();

    final orders = await _fetchAllOrderBookSummaries();
    final allocated = orders
        .where((order) => names.contains(order.factory.trim().toLowerCase()))
        .toList();
    if (allocated.isEmpty) return const FactoryUsage();

    final allocatedIds = allocated.map((order) => order.id).toSet();
    var costSheetCount = 0;
    try {
      final costSheets = await _fetchApi.fetchCostSheetList();
      costSheetCount = costSheets
          .where((sheet) => allocatedIds.contains(sheet.orderBookId))
          .length;
    } on Exception {
      // The order count alone already blocks the delete; a cost-sheet list
      // that fails to load only costs the extra detail in the popup.
    }

    return FactoryUsage(
      orderLabels: [
        for (final order in allocated)
          order.styleNum.trim().isEmpty
              ? 'Order #${order.id}'
              : order.styleNum.trim(),
      ],
      costSheetCount: costSheetCount,
    );
  }

  /// GET /orderbook is paged, so walk every page — stopping on a short page
  /// — rather than checking only the newest rows and deleting a factory that
  /// an older order still points at.
  Future<List<OrderBookSummary>> _fetchAllOrderBookSummaries() async {
    const pageSize = 200;
    const maxPages = 50;
    final all = <OrderBookSummary>[];
    for (var page = 1; page <= maxPages; page++) {
      final rows = await _fetchApi.fetchOrderBookSummaries(
        page: page,
        pageSize: pageSize,
      );
      all.addAll(rows);
      if (rows.length < pageSize) break;
    }
    return all;
  }

  /// Calls DELETE /factories/:id from the row action menu. Throws
  /// [FactoryApiException] on failure. A 404 means the factory is already
  /// deleted (e.g. from another tab), so the stale row is just dropped.
  Future<void> deleteCompany(int id) async {
    try {
      await _fetchApi.deleteFactory(id);
    } on FactoryApiException catch (e) {
      if (e.statusCode != 404) rethrow;
    }
    companies = companies.where((company) => company.id != id).toList();
    notifyListeners();
  }

  @override
  void dispose() {
    _fetchApi.close();
    super.dispose();
  }
}
