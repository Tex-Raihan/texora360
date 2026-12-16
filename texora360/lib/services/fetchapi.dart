import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../config/api_config.dart';
import 'api_error_message.dart';
import '../model/buyer/buyer.dart';
import '../model/client/client.dart';
import '../model/capacity_board/capacity_board_model.dart';
import '../model/conversation/direct_conversation_model.dart';
import '../model/conversation/direct_message_model.dart';
import '../model/consumption_control/cad_dashboard_model.dart';
import '../model/consumption_control/fabric_review_model.dart';
import '../model/consumption_control/fabric_review_details_model.dart';
import '../model/consumption_control/fabric_review_document_model.dart';
import '../model/consumption_control/trims_and_others_model.dart';
import '../model/consumption_control/trims_and_others_details_model.dart';
import '../model/company/factory_model.dart';
import '../model/cost_sheet/cost_sheet_activity_model.dart';
import '../model/cost_sheet/cost_sheet_message_model.dart';
import '../model/cost_sheet/cost_sheet_model.dart';
import '../model/cost_sheet/revision_log_update_order_model.dart';
import '../model/cost_sheet/material_master_list.dart';
import '../model/efficiency/efficiency_other.dart';
import '../model/efficiency/efficiency_req_model.dart';
import '../model/list_query/list_query.dart';
import '../model/materials_booking/awaiting_pi_model.dart';
import '../model/materials_booking/materials_booking_model.dart';
import '../model/monthly_capacity/monthly_capacity_configuration_model.dart';
import '../model/monthly_capacity/monthly_capacity_model.dart';
import '../model/monthly_capacity/monthly_overview_model.dart';
import '../model/monthly_performance/monthly_performance_model.dart';
import '../model/merchant_dashboard/merchant_dashboard_model.dart';
import '../model/order_book/order_book_import_result_model.dart';
import '../model/order_book/order_book_model.dart';
import '../model/order_book/order_book_pending_breakdown_model.dart';
import '../model/order_book/order_book_summary_model.dart';
import '../model/order_book/po_auto_extract_model.dart';
import '../model/order_projection/order_projection_model.dart';
import '../model/order_projection/order_projection_summary_model.dart';
import '../model/po_order_book/po_order_book_summary_model.dart';
import '../model/po_order_book/po_order_book_order_summary_model.dart';
import '../model/po_order_book/po_change_request_model.dart';
import '../model/po_order_book/po_order_book_model.dart';
import '../model/role_permission/app_user_model.dart';
import '../model/role_permission/access_group_model.dart';
import '../model/role_permission/cad_buyer_assignment_model.dart';
import '../model/role_permission/user_permissions_model.dart';
import '../model/role_permission/role_model.dart';
import '../model/role_permission/role_permission_template_model.dart';
import '../model/sap/sap_models.dart';
import '../model/sourcing/procurement_dashboard_models.dart';
import '../model/sourcing/sourcing_models.dart';
import '../model/status/statusmap.dart';
import '../model/supplier/supplier_model.dart';
import '../model/supplier/supplier_business_change_model.dart';
import '../model/supplier/supplier_insights_model.dart';
import '../model/supplier/supplier_buyer_nomination_model.dart';
import '../models/item_detail_comment_model.dart';
import 'auth_api.dart';
import 'auth_storage.dart';
import 'version_conflict.dart';

/// Thrown when backend2 rejects a request. [statusCode] lets callers branch
/// on 404 (not found) vs 422 (validation) vs anything else, and
/// [fieldErrors] carries the per-field failures backend2's
/// respondValidationError (backend2/controllers/buyer_controller.go) sends
/// back on a 422 — a JSON array under "errors", not a map (see
/// backend2/models/validation.go's ValidationErrors.Errors).
class BuyerApiException implements Exception {
  final int statusCode;
  final String message;
  final List<BuyerFieldError>? fieldErrors;

  BuyerApiException(this.statusCode, this.message, {this.fieldErrors});

  @override
  String toString() => 'BuyerApiException($statusCode): $message';
}

/// Thrown when backend2 rejects an efficiency request
/// (backend2/controllers/efficiency_controller.go).
class EfficiencyApiException implements Exception {
  final int statusCode;
  final String message;

  EfficiencyApiException(this.statusCode, this.message);

  @override
  String toString() => message;
}

/// Thrown when backend2 rejects a factory request — same role as
/// [BuyerApiException], kept as its own type since the field errors it
/// carries are [FactoryFieldError] (a different resource's shape).
class FactoryApiException implements Exception {
  final int statusCode;
  final String message;
  final List<FactoryFieldError>? fieldErrors;

  FactoryApiException(this.statusCode, this.message, {this.fieldErrors});

  @override
  String toString() => 'FactoryApiException($statusCode): $message';
}

/// Thrown when backend2 rejects an order-book request — same role as
/// [BuyerApiException], kept as its own type since the field errors it
/// carries are [OrderBookFieldError] (a different resource's shape).
class OrderBookApiException implements Exception {
  final int statusCode;
  final String message;
  final List<OrderBookFieldError>? fieldErrors;

  OrderBookApiException(this.statusCode, this.message, {this.fieldErrors});

  @override
  String toString() => 'OrderBookApiException($statusCode): $message';
}

/// Thrown when backend2 rejects a PO-order-book request — same role as
/// [OrderBookApiException], kept as its own type since the field errors it
/// carries are [PoOrderBookFieldError] (a different resource's shape).
class PoOrderBookApiException implements Exception {
  final int statusCode;
  final String message;
  final List<PoOrderBookFieldError>? fieldErrors;

  /// The server's error code: e.g. `duplicate_po` (another live PO of the
  /// buyer holds the number — see [duplicate]), `po_locked` (the PO's status
  /// doesn't allow the edit), `cost_sheet_not_approved` (submit gate).
  final String code;

  /// The PO already holding the number, on a `duplicate_po` error.
  final DuplicatePoInfo? duplicate;

  PoOrderBookApiException(
    this.statusCode,
    this.message, {
    this.fieldErrors,
    this.code = '',
    this.duplicate,
  });

  @override
  String toString() => 'PoOrderBookApiException($statusCode): $message';
}

/// Thrown when backend2 rejects an order-projection request.
class OrderProjectionApiException implements Exception {
  final int statusCode;
  final String message;
  final List<OrderProjectionFieldError>? fieldErrors;

  OrderProjectionApiException(
    this.statusCode,
    this.message, {
    this.fieldErrors,
  });

  @override
  String toString() => 'OrderProjectionApiException($statusCode): $message';
}

class CostSheetApiException implements Exception {
  final int statusCode;
  final String message;

  CostSheetApiException(this.statusCode, this.message);

  @override
  String toString() => message;
}

/// The result of one POST /upload/orderbook-style-image call — a single
/// image's full-size and thumbnail WebP URLs (backend2/fileuploader/
/// orderbook_style_image.go), ready to append onto OrderBook.styleImages/
/// styleImageThumbnails at the same index.
class OrderBookStyleImageUpload {
  final String url;
  final String thumbnailUrl;

  const OrderBookStyleImageUpload({
    required this.url,
    required this.thumbnailUrl,
  });
}

/// Talks to backend2's HTTP API (backend2/routes/routes.go) — every
/// resource's calls live on this one client so callers only ever need one
/// FetchApi instance, rather than a separate *Api class per resource.
///
/// Buyer endpoints:
///   GET    /buyers/summary
///   POST   /buyers
///   GET    /buyers/:id
///   PUT    /buyers/:id
///   PATCH  /buyers/:id
///   DELETE /buyers/:id
///
/// Supplier endpoints (backend2/controllers/supplier_controller.go):
///   GET    /suppliers/summary
///   POST   /suppliers
///   GET    /suppliers/:id
///   PUT    /suppliers/:id
///   PATCH  /suppliers/:id
///   DELETE /suppliers/:id
///   POST   /suppliers/:id/source-review       (Source, external only)
///   POST   /suppliers/:id/send-for-approval   (Audit)
///   POST   /suppliers/:id/final-approve       (CEO)
///
/// Supplier portal endpoints (a signed-in external supplier's own
/// application; backend2/controllers/supplier_portal_controller.go):
///   GET    /supplier-portal/me
///   PATCH  /supplier-portal/me/general
///   PUT    /supplier-portal/me/commercial
///   POST   /supplier-portal/me/submit
///   POST   /supplier-portal/upload
///
/// Factory endpoints (backend2/controllers/factory_controller.go):
///   GET    /factories
///   GET    /factories/:id
///   POST   /factories
///   PATCH  /factories/:id
///
/// Efficiency endpoints (backend2/controllers/efficiency_controller.go):
///   GET    /efficiencies
///   POST   /efficiencies
///   PUT    /efficiencies/:id
///   DELETE /efficiencies/:id
///
/// Efficiency "Other Data" endpoints
/// (backend2/controllers/efficiency_other_controller.go):
///   GET    /efficiency-other
///   POST   /efficiency-other
///   PUT    /efficiency-other/:id
///
/// OrderBook endpoints (backend2/controllers/registry.go's generic
/// controller, backed by models.OrderBook):
///   GET    /orderbook
///   GET    /orderbook/:id
///   POST   /orderbook
///   PATCH  /orderbook/:id
///   DELETE /orderbook/:id
///   POST   /upload/orderbook-style-image
///
/// PoOrderBook endpoints (backend2/controllers/registry.go's generic
/// controller, backed by models.PoOrderBook):
///   GET    /po-orderbook
///   GET    /po-orderbook/:id
///   POST   /po-orderbook
///   PATCH  /po-orderbook/:id
///   DELETE /po-orderbook/:id
///
/// Cost sheet endpoints (backend2/controllers/cost_sheet_order_controller.go):
///   GET    /cost-sheets/list
///   GET    /cost-sheets/order-numbers
///   GET    /cost-sheets/order-book/:id
///   PUT    /cost-sheets/order-book/:id
///   POST   /cost-sheets/order-book/:id/rows
///   DELETE /cost-sheets/order-book/:id/rows
///   PUT    /cost-sheets/order-book/:id/rows
///   POST   /upload/item-image
///
/// Monthly Capacity/Performance/Overview endpoints (backend2/controllers/
/// monthly_capacity_controller.go, monthly_performance_controller.go,
/// monthly_overview_controller.go) — the Block Capacity page's per-factory,
/// per-year 12-month data-entry grids:
///   GET /factories/:id/capacity/:year
///   PUT /factories/:id/capacity/:year
///   GET /factories/:id/performance/:year
///   PUT /factories/:id/performance/:year
///   GET /factories/:id/overview/:year
///
/// Capacity Board endpoint (backend2/controllers/capacity_board_controller.go)
/// — the whole dashboard, every figure calculated server-side:
///   GET /capacity-board?year=&factoryIds=&buyerIds=&quarters=&months=
///
/// Every method throws [BuyerApiException]/[OrderBookApiException] on a
/// non-2xx response instead of returning null/false, so callers can't
/// silently ignore a failed save.
class FetchApi {
  FetchApi({http.Client? client, AuthApi? authApi})
    : _client = client ?? http.Client(),
      _authApi = authApi ?? AuthApi();

  final http.Client _client;
  final AuthApi _authApi;

  static const _jsonHeaders = {'Content-Type': 'application/json'};

  /// True when the most recent write was accepted but merged on top of
  /// changes someone else saved meanwhile (backend2 answers with an
  /// `X-Merged-From` header). The returned record already contains both
  /// sets of changes; callers may show a "merged with the other person's changes"
  /// notice and must adopt the returned record and its version.
  bool lastWriteMerged = false;

  /// The record version backend2 reported on the most recent write that has
  /// no body to carry it (a 204), via `X-Record-Version`; null otherwise.
  int? lastRecordVersion;

  /// GET /fabric-reviews — the CAD Fabric Review list.
  Future<FabricReviewPage> fetchFabricReviews({
    int page = 1,
    int pageSize = 15,
    String search = '',
    String status = '',
    bool? submitted,
    bool scopeAll = false,
  }) async {
    final response = await _authorizedRequest(
      'GET',
      apiUri('/fabric-reviews', {
        'page': page.toString(),
        'pageSize': pageSize.clamp(1, 100).toString(),
        if (search.trim().isNotEmpty) 'q': search.trim(),
        if (status.trim().isNotEmpty) 'status': status.trim(),
        if (submitted != null) 'submitted': submitted.toString(),
        if (scopeAll) 'scope': 'all',
      }),
    );
    return FabricReviewPage.fromJson(
      _decodeOrThrow(response) as Map<String, dynamic>,
    );
  }

  /// GET /fabric-reviews/:id — the selected fabric line's CAD details.
  Future<FabricReviewDetails> fetchFabricReviewDetails(int itemId) async {
    final response = await _authorizedRequest(
      'GET',
      apiUri('/fabric-reviews/$itemId'),
    );
    return FabricReviewDetails.fromJson(
      _decodeOrThrow(response) as Map<String, dynamic>,
    );
  }

  /// GET /fabric-reviews/:id/documents — stored Supporting Documents rows.
  Future<FabricReviewDocuments> fetchFabricReviewDocuments(int itemId) async {
    final response = await _authorizedRequest(
      'GET',
      apiUri('/fabric-reviews/$itemId/documents'),
    );
    return FabricReviewDocuments.fromJson(
      _decodeOrThrow(response) as Map<String, dynamic>,
    );
  }

  /// POST /fabric-reviews/:id/documents — creates a Supporting Documents row.
  Future<FabricReviewDocument> createFabricReviewDocument(
    int itemId, {
    String documentName = '',
  }) async {
    final response = await _authorizedRequest(
      'POST',
      apiUri('/fabric-reviews/$itemId/documents'),
      headers: _jsonHeaders,
      body: jsonEncode({'documentName': documentName}),
    );
    return FabricReviewDocument.fromJson(
      _decodeOrThrow(response) as Map<String, dynamic>,
    );
  }

  /// PATCH /fabric-reviews/:id/documents/:docId — renames or attaches a file.
  Future<FabricReviewDocument> updateFabricReviewDocument(
    int itemId,
    int documentId, {
    String? documentName,
    String? fileUrl,
    String? fileName,
    int? fileSize,
  }) async {
    final response = await _authorizedRequest(
      'PATCH',
      apiUri('/fabric-reviews/$itemId/documents/$documentId'),
      headers: _jsonHeaders,
      body: jsonEncode({
        if (documentName != null) 'documentName': documentName,
        if (fileUrl != null) 'fileUrl': fileUrl,
        if (fileName != null) 'fileName': fileName,
        if (fileSize != null) 'fileSize': fileSize,
      }),
    );
    return FabricReviewDocument.fromJson(
      _decodeOrThrow(response) as Map<String, dynamic>,
    );
  }

  /// DELETE /fabric-reviews/:id/documents/:docId.
  Future<void> deleteFabricReviewDocument(int itemId, int documentId) async {
    final response = await _authorizedRequest(
      'DELETE',
      apiUri('/fabric-reviews/$itemId/documents/$documentId'),
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      _decodeOrThrow(response);
    }
  }

  /// POST /fabric-reviews/:id/submit — submits the CAD review and returns
  Future<FabricReviewDetails> submitFabricReview(
    int itemId, {
    required Map<String, dynamic> finalConsumption,
  }) async {
    final response = await _authorizedRequest(
      'POST',
      apiUri('/fabric-reviews/$itemId/submit'),
      headers: _jsonHeaders,
      body: jsonEncode(finalConsumption),
    );
    return FabricReviewDetails.fromJson(
      _decodeOrThrow(response) as Map<String, dynamic>,
    );
  }

  /// GET /fabric-reviews/:id/queries — every query on fabric line [itemId],
  /// oldest first.
  Future<List<FabricReviewQuery>> fetchFabricReviewQueries(int itemId) async {
    if (itemId <= 0) throw ArgumentError.value(itemId, 'itemId');
    final response = await _authorizedRequest(
      'GET',
      apiUri('/fabric-reviews/$itemId/queries'),
    );
    final body = _decodeOrThrow(response);
    if (body is! Map<String, dynamic> || body['items'] is! List) {
      throw StateError('Expected an items array in the Fabric queries response.');
    }
    return (body['items'] as List)
        .whereType<Map<String, dynamic>>()
        .map(FabricReviewQuery.fromJson)
        .toList();
  }

  /// POST /fabric-reviews/:id/queries — raises a query on fabric line
  /// [itemId] for the cost sheet's merchandiser.
  Future<FabricReviewQuery> createFabricReviewQuery(
    int itemId, {
    required String title,
    required String description,
  }) async {
    final response = await _authorizedRequest(
      'POST',
      apiUri('/fabric-reviews/$itemId/queries'),
      headers: _jsonHeaders,
      body: jsonEncode({'title': title, 'description': description}),
    );
    return FabricReviewQuery.fromJson(
      _decodeOrThrow(response) as Map<String, dynamic>,
    );
  }

  /// POST /item-queries/:id/answer — the merchandiser's answer to a Fabric
  /// Review query.
  ///
  /// A file already uploaded ([uploadFile]) may go with it: its URL, name
  /// and size are kept on the query.
  Future<FabricReviewQuery> answerFabricReviewQuery(
    int queryId, {
    required String answer,
    String? attachmentUrl,
    String? attachmentName,
    int? attachmentSize,
  }) async {
    final response = await _authorizedRequest(
      'POST',
      apiUri('/item-queries/$queryId/answer'),
      headers: _jsonHeaders,
      body: jsonEncode({
        'answer': answer,
        if (attachmentUrl != null && attachmentUrl.isNotEmpty) ...{
          'attachmentUrl': attachmentUrl,
          'attachmentName': attachmentName ?? '',
          'attachmentSize': attachmentSize ?? 0,
        },
      }),
    );
    return FabricReviewQuery.fromJson(
      _decodeOrThrow(response) as Map<String, dynamic>,
    );
  }

  /// POST /item-queries/:id/read — the asker opened a Fabric Review
  /// query's answer.
  Future<FabricReviewQuery> markFabricReviewQueryRead(int queryId) async {
    final response = await _authorizedRequest(
      'POST',
      apiUri('/item-queries/$queryId/read'),
      headers: _jsonHeaders,
      body: '{}',
    );
    return FabricReviewQuery.fromJson(
      _decodeOrThrow(response) as Map<String, dynamic>,
    );
  }

  /// GET /cad-dashboard/open-tasks — one tab of the CAD Dashboard's Open
  /// Tasks card, plus the badge count of every tab under the same filters.
  ///
  /// [tab] is "fabric" (the default), "stitching" or "packing". The empty
  /// strings and the dropdown placeholders ("All Buyers", "Factory") mean
  /// "no filter"; [from] / [to] are YYYY-MM-DD shipment dates.
  Future<CadOpenTasksPage> fetchCadOpenTasks({
    String tab = 'fabric',
    String buyer = '',
    String factory = '',
    String from = '',
    String to = '',
    String search = '',
    bool scopeAll = false,
    int page = 1,
    int pageSize = 10,
  }) async {
    final response = await _authorizedRequest(
      'GET',
      apiUri('/cad-dashboard/open-tasks', {
        'tab': tab,
        'page': page.toString(),
        'pageSize': pageSize.clamp(1, 100).toString(),
        if (buyer.trim().isNotEmpty) 'buyer': buyer.trim(),
        if (factory.trim().isNotEmpty) 'factory': factory.trim(),
        if (from.trim().isNotEmpty) 'from': from.trim(),
        if (to.trim().isNotEmpty) 'to': to.trim(),
        if (search.trim().isNotEmpty) 'q': search.trim(),
        if (scopeAll) 'scope': 'all',
      }),
    );
    return CadOpenTasksPage.fromJson(
      _decodeOrThrow(response) as Map<String, dynamic>,
    );
  }

  /// GET /trims-and-others — the CAD Trims And Others list.
  Future<TrimsAndOthersPage> fetchTrimsAndOthers({
    int page = 1,
    int pageSize = 15,
    String search = '',
    String status = '',
    String category = '',
    bool? submitted,
    bool scopeAll = false,
  }) async {
    final response = await _authorizedRequest(
      'GET',
      apiUri('/trims-and-others', {
        'page': page.toString(),
        'pageSize': pageSize.clamp(1, 100).toString(),
        if (search.trim().isNotEmpty) 'q': search.trim(),
        if (status.trim().isNotEmpty) 'status': status.trim(),
        if (category.trim().isNotEmpty) 'category': category.trim(),
        if (submitted != null) 'submitted': submitted.toString(),
        if (scopeAll) 'scope': 'all',
      }),
    );
    return TrimsAndOthersPage.fromJson(
      _decodeOrThrow(response) as Map<String, dynamic>,
    );
  }

  /// GET /trims-and-others/:id or /trims-and-others/order-book/:id.
  Future<TrimsAndOthersDetails> fetchTrimsAndOthersDetails({
    int? costSheetId,
    int? orderBookId,
    String category = '',
  }) async {
    final path = orderBookId != null && orderBookId > 0
        ? '/trims-and-others/order-book/$orderBookId'
        : costSheetId != null && costSheetId > 0
        ? '/trims-and-others/$costSheetId'
        : throw ArgumentError('A valid costSheetId or orderBookId is required.');
    final response = await _authorizedRequest(
      'GET',
      apiUri(path, {
        if (category.trim().isNotEmpty) 'category': category.trim(),
      }),
    );
    return TrimsAndOthersDetails.fromJson(
      _decodeOrThrow(response) as Map<String, dynamic>,
    );
  }

  /// GET /trims-and-others/items/:id/queries.
  Future<List<TrimsReviewQuery>> fetchTrimsItemQueries(int itemId) async {
    if (itemId <= 0) throw ArgumentError.value(itemId, 'itemId');
    final response = await _authorizedRequest(
      'GET',
      apiUri('/trims-and-others/items/$itemId/queries'),
    );
    final body = _decodeOrThrow(response);
    if (body is! Map<String, dynamic> || body['items'] is! List) {
      throw StateError('Expected an items array in the Trims queries response.');
    }
    return (body['items'] as List)
        .whereType<Map<String, dynamic>>()
        .map(TrimsReviewQuery.fromJson)
        .toList();
  }

  /// POST /trims-and-others/items/:id/queries.
  Future<TrimsReviewQuery> createTrimsItemQuery(
    int itemId, {
    required String title,
    required String description,
  }) async {
    final response = await _authorizedRequest(
      'POST',
      apiUri('/trims-and-others/items/$itemId/queries'),
      headers: _jsonHeaders,
      body: jsonEncode({'title': title, 'description': description}),
    );
    return TrimsReviewQuery.fromJson(
      _decodeOrThrow(response) as Map<String, dynamic>,
    );
  }

  /// POST /item-queries/:id/answer.
  Future<TrimsReviewQuery> answerTrimsItemQuery(
    int queryId, {
    required String answer,
  }) async {
    final response = await _authorizedRequest(
      'POST',
      apiUri('/item-queries/$queryId/answer'),
      headers: _jsonHeaders,
      body: jsonEncode({'answer': answer}),
    );
    return TrimsReviewQuery.fromJson(
      _decodeOrThrow(response) as Map<String, dynamic>,
    );
  }

  /// POST /item-queries/:id/read.
  Future<TrimsReviewQuery> markTrimsItemQueryRead(int queryId) async {
    final response = await _authorizedRequest(
      'POST',
      apiUri('/item-queries/$queryId/read'),
      headers: _jsonHeaders,
      body: '{}',
    );
    return TrimsReviewQuery.fromJson(
      _decodeOrThrow(response) as Map<String, dynamic>,
    );
  }

  /// POST /item-queries/:id/confirm.
  Future<TrimsReviewQuery> confirmTrimsItemQuery(int queryId) async {
    final response = await _authorizedRequest(
      'POST',
      apiUri('/item-queries/$queryId/confirm'),
      headers: _jsonHeaders,
      body: '{}',
    );
    return TrimsReviewQuery.fromJson(
      _decodeOrThrow(response) as Map<String, dynamic>,
    );
  }

  /// POST /trims-and-others/:id/submit (or /order-book/:id/submit).
  Future<Map<String, dynamic>> submitTrimsAndOthers({
    int? costSheetId,
    int? orderBookId,
    required List<int> itemIds,
    required List<Map<String, dynamic>> items,
  }) async {
    final path = orderBookId != null && orderBookId > 0
        ? '/trims-and-others/order-book/$orderBookId/submit'
        : costSheetId != null && costSheetId > 0
        ? '/trims-and-others/$costSheetId/submit'
        : throw ArgumentError('A valid costSheetId or orderBookId is required.');
    final response = await _authorizedRequest(
      'POST',
      apiUri(path),
      headers: _jsonHeaders,
      body: jsonEncode({'itemIds': itemIds, 'items': items}),
    );
    return _decodeOrThrow(response) as Map<String, dynamic>;
  }


  Future<TrimsAndOthersDetailLine> patchTrimsReviewItem(
    int itemId, {
    required double cctWaste,
    required bool approved,
  }) async {
    if (itemId <= 0) throw ArgumentError.value(itemId, 'itemId');
    final response = await _authorizedRequest(
      'PATCH',
      apiUri('/trims-and-others/items/$itemId'),
      headers: _jsonHeaders,
      body: jsonEncode({'cctWaste': cctWaste, 'approved': approved}),
    );
    return TrimsAndOthersDetailLine.fromJson(
      _decodeOrThrow(response) as Map<String, dynamic>,
    );
  }

  /// The complete Merchant Dashboard in one consistent server-side read.
  ///
  /// [buyerId] narrows every section to one buyer, by id (#1855); [buyer]
  /// does by name, for callers without the id.
  Future<MerchantDashboard> fetchMerchantDashboard({
    String? scope,
    int? buyerId,
    String? buyer,
    String? factory,
    int limit = 10,
  }) async {
    final response = await _authorizedRequest(
      'GET',
      apiUri('/merchant/dashboard', {
        if (scope != null && scope.isNotEmpty) 'scope': scope,
        if (buyerId != null && buyerId > 0) 'buyerId': '$buyerId',
        if (buyer != null && buyer.isNotEmpty) 'buyer': buyer,
        if (factory != null && factory.isNotEmpty) 'factory': factory,
        'limit': '$limit',
      }),
    );
    return MerchantDashboard.fromJson(
      _decodeOrThrowCostSheet(response) as Map<String, dynamic>,
    );
  }

  /// GET /merchant/dashboard/stats — the six cards for the signed-in
  /// merchant, without loading the dashboard's list sections.
  Future<MerchantDashboardStats> fetchMerchantDashboardStats({
    String? scope,
    int? buyerId,
    String? buyer,
    String? factory,
  }) async {
    final response = await _authorizedRequest(
      'GET',
      apiUri('/merchant/dashboard/stats', {
        if (scope != null && scope.isNotEmpty) 'scope': scope,
        if (buyerId != null && buyerId > 0) 'buyerId': '$buyerId',
        if (buyer != null && buyer.isNotEmpty) 'buyer': buyer,
        if (factory != null && factory.isNotEmpty) 'factory': factory,
      }),
    );
    return MerchantDashboardStats.fromJson(
      _decodeOrThrowCostSheet(response) as Map<String, dynamic>,
    );
  }

  /// GET /rbac/permission-templates — the backend catalog that defines the
  /// permissions shown in Role Permission administration.
  Future<List<RolePermissionTemplate>> fetchRolePermissionTemplates() async {
    // The server caps a page at 100 (dbmodel.MaxPageSize) whatever pageSize
    // asks for, and the catalog is longer than that — so read every page,
    // or the Role Permission page silently loses the oldest templates
    // (Cost Sheet's Edit and Merchant groups among them).
    final templates = <RolePermissionTemplate>[];
    for (var page = 1; ; page++) {
      final body = _decodeOrThrow(
        await _authorizedRequest(
          'GET',
          apiUri('/rbac/permission-templates', {
            'scope': 'all',
            'pageSize': '500',
            'page': '$page',
          }),
        ),
      );
      final items = _genericListItems(body);
      templates.addAll(
        items.map(
          (entry) =>
              RolePermissionTemplate.fromJson(entry as Map<String, dynamic>),
        ),
      );
      final total = body is Map<String, dynamic> && body['totalCount'] is num
          ? (body['totalCount'] as num).toInt()
          : templates.length;
      if (items.isEmpty || templates.length >= total) break;
    }
    return templates;
  }

  /// GET /rbac/permissions — returns the existing permission keys that the
  /// role-grant endpoint accepts.
  Future<RolePermissionTemplate> fetchRolePermissionTemplate(int id) async {
    final response = await _authorizedRequest(
      'GET',
      apiUri('/rbac/permission-templates/$id'),
    );
    return RolePermissionTemplate.fromJson(
      _decodeOrThrow(response) as Map<String, dynamic>,
    );
  }

  Future<RolePermissionTemplate> createRolePermissionTemplate(
    RolePermissionTemplate template,
  ) async {
    final response = await _authorizedRequest(
      'POST',
      apiUri('/rbac/permission-templates'),
      headers: _jsonHeaders,
      body: jsonEncode(template.toJson()),
    );
    return RolePermissionTemplate.fromJson(
      _decodeOrThrow(response) as Map<String, dynamic>,
    );
  }

  Future<RolePermissionTemplate> updateRolePermissionTemplate(
    RolePermissionTemplate template, {
    int? version,
  }) async {
    final response = await _authorizedRequest(
      'PUT',
      apiUri('/rbac/permission-templates/${template.id}'),
      headers: _jsonHeaders,
      body: jsonEncode(template.toJson()),
      version: version,
    );
    return RolePermissionTemplate.fromJson(
      _decodeOrThrow(response) as Map<String, dynamic>,
    );
  }

  Future<RolePermissionTemplate> patchRolePermissionTemplate(
    int id,
    Map<String, dynamic> changes, {
    int? version,
  }) async {
    final response = await _authorizedRequest(
      'PATCH',
      apiUri('/rbac/permission-templates/$id'),
      headers: _jsonHeaders,
      body: jsonEncode(changes),
      version: version,
    );
    return RolePermissionTemplate.fromJson(
      _decodeOrThrow(response) as Map<String, dynamic>,
    );
  }

  Future<void> deleteRolePermissionTemplate(int id, {int? version}) async {
    final response = await _authorizedRequest(
      'DELETE',
      apiUri('/rbac/permission-templates/$id'),
      version: version,
    );
    if (response.statusCode != 204 && response.statusCode != 200) {
      _decodeOrThrow(response);
    }
  }

  /// Generic scoped list routes return `{items, totalCount}`. Accepting a raw
  /// list as well keeps this client compatible with older API deployments.
  List<dynamic> _genericListItems(dynamic body) {
    if (body is List) return body;
    if (body is Map<String, dynamic> && body['items'] is List) {
      return body['items'] as List<dynamic>;
    }
    throw StateError('Expected a generic list response with an items array.');
  }

  /// GET /rbac/roles — every role, each with the template selections it
  /// stores in `permissions`.
  Future<List<Role>> fetchRoles() async {
    final response = await _authorizedRequest(
      'GET',
      apiUri('/rbac/roles', {'scope': 'all', 'pageSize': '500'}),
    );
    return _genericListItems(
      _decodeOrThrow(response),
    ).map((e) => Role.fromJson(e as Map<String, dynamic>)).toList();
  }

  /// GET /rbac/roles/:id.
  Future<Role> fetchRole(int id) async {
    final response = await _authorizedRequest('GET', apiUri('/rbac/roles/$id'));
    return Role.fromJson(_decodeOrThrow(response) as Map<String, dynamic>);
  }

  /// POST /rbac/roles — creates a role together with its template
  /// selections. The server validates the codes and grants the matching
  /// permissions in the same transaction.
  Future<Role> createRole({
    required String name,
    required String description,
    required List<RolePermissionSelection> permissions,
  }) async {
    final response = await _authorizedRequest(
      'POST',
      apiUri('/rbac/roles'),
      headers: _jsonHeaders,
      body: jsonEncode({
        'name': name,
        'description': description,
        'permissions': permissions.map((p) => p.toJson()).toList(),
      }),
    );
    return Role.fromJson(_decodeOrThrow(response) as Map<String, dynamic>);
  }

  /// PATCH /rbac/roles/:id against the version the role was loaded at. A
  /// role's name is immutable, so only description and permissions go out.
  Future<Role> updateRole(
    Role role, {
    required String description,
    required List<RolePermissionSelection> permissions,
  }) async {
    final response = await _authorizedRequest(
      'PATCH',
      apiUri('/rbac/roles/${role.id}'),
      headers: _jsonHeaders,
      body: jsonEncode({
        'description': description,
        'permissions': permissions.map((p) => p.toJson()).toList(),
      }),
      version: role.version,
    );
    return Role.fromJson(_decodeOrThrow(response) as Map<String, dynamic>);
  }

  /// GET /users — every user account (User List page). Needs user:manage.
  Future<List<AppUser>> fetchUsers() async {
    final response = await _authorizedRequest('GET', apiUri('/users'));
    return _genericListItems(
      _decodeOrThrow(response),
    ).map((e) => AppUser.fromJson(e as Map<String, dynamic>)).toList();
  }

  /// GET /conversations — the authenticated user's real conversation people.
  /// backend2 includes each person's name, role and latest message preview.
  Future<List<DirectConversation>> fetchConversations({String search = ''}) async {
    final response = await _authorizedRequest(
      'GET',
      apiUri('/conversations', {
        'limit': '50',
        if (search.trim().isNotEmpty) 'search': search.trim(),
      }),
    );
    final body = _decodeOrThrow(response) as Map<String, dynamic>;
    final items = body['items'];
    if (items is! List) return const [];
    return items
        .whereType<Map<String, dynamic>>()
        .map(DirectConversation.fromJson)
        .toList();
  }

  /// GET /conversation-people — all active internal users, including users
  /// with whom the caller has not started a conversation yet.
  Future<List<DirectConversation>> fetchConversationPeople() async {
    final response = await _authorizedRequest(
      'GET',
      apiUri('/conversation-people'),
    );
    final body = _decodeOrThrow(response) as Map<String, dynamic>;
    final items = body['items'];
    if (items is! List) return const [];
    final people = items
        .whereType<Map<String, dynamic>>()
        .map((item) => DirectConversation.fromJson({'user': item}))
        .toList();

    // Overlay the inbox's latest-message timestamps so a newly active person
    // is shown first, while users with no messages remain in the directory.
    try {
      final inboxResponse = await _authorizedRequest(
        'GET',
        apiUri('/conversations', {'limit': '100'}),
      );
      final inbox = _decodeOrThrow(inboxResponse) as Map<String, dynamic>;
      final inboxItems = inbox['items'];
      if (inboxItems is List) {
        final recent = inboxItems
            .whereType<Map<String, dynamic>>()
            .map(DirectConversation.fromJson)
            .toList();
        final byId = {for (final person in people) person.id: person};
        for (final person in recent) {
          byId[person.id] = person;
        }
        people
          ..clear()
          ..addAll(byId.values)
          ..sort((a, b) {
            final aDate = DateTime.tryParse(a.createdAt);
            final bDate = DateTime.tryParse(b.createdAt);
            if (aDate == null && bDate == null) return a.name.compareTo(b.name);
            if (aDate == null) return 1;
            if (bDate == null) return -1;
            return bDate.compareTo(aDate);
          });
      }
    } catch (_) {
      // The complete directory is still useful if the inbox request fails.
    }
    return people;
  }

  Future<List<DirectMessage>> fetchConversationMessages(int userId) async {
    final response = await _authorizedRequest(
      'GET',
      apiUri('/conversations/$userId/messages', {'limit': '100'}),
    );
    final body = _decodeOrThrow(response) as Map<String, dynamic>;
    final items = body['items'];
    if (items is! List) return const [];
    return items.whereType<Map<String, dynamic>>().map(DirectMessage.fromJson).toList().reversed.toList();
  }

  Future<DirectMessage> sendConversationMessage(int userId, String message, {List<Map<String, dynamic>> attachments = const []}) async {
    final response = await _authorizedRequest(
      'POST',
      apiUri('/conversations/$userId/messages'),
      headers: _jsonHeaders,
      body: jsonEncode({'message': message, 'attachments': attachments}),
    );
    return DirectMessage.fromJson(_decodeOrThrow(response) as Map<String, dynamic>);
  }

  /// PATCH /users/:id/role — changes which role a user holds and saves it.
  /// backend2 also signs them out of other sessions (revokes their refresh
  /// tokens), so the new role applies from their next login. Answers the
  /// updated user.
  Future<AppUser> updateUserRole(int userId, String role) async {
    final response = await _authorizedRequest(
      'PATCH',
      apiUri('/users/$userId/role'),
      headers: _jsonHeaders,
      body: jsonEncode({'role': role}),
    );
    final body = _decodeOrThrow(response) as Map<String, dynamic>;
    return AppUser.fromJson(body['user'] as Map<String, dynamic>);
  }

  /// GET /cad-buyer-assignments — every CAD user with their assigned buyer
  /// ids, and every buyer (CAD Buyer Assignment page). Needs
  /// cs_assign_cad_buyer.
  Future<CadBuyerAssignments> fetchCadBuyerAssignments() async {
    final response = await _authorizedRequest(
      'GET',
      apiUri('/cad-buyer-assignments'),
    );
    return CadBuyerAssignments.fromJson(
      _decodeOrThrow(response) as Map<String, dynamic>,
    );
  }

  /// PUT /cad-buyer-assignments/:userId — replaces which buyers' cost sheets
  /// the CAD user sees and works on (an empty list clears them). Answers
  /// the user with their saved buyer ids.
  Future<CadUser> saveCadUserBuyers(int userId, List<int> buyerIds) async {
    final response = await _authorizedRequest(
      'PUT',
      apiUri('/cad-buyer-assignments/$userId'),
      headers: _jsonHeaders,
      body: jsonEncode({'buyerIds': buyerIds}),
    );
    return CadUser.fromJson(_decodeOrThrow(response) as Map<String, dynamic>);
  }

  // ---- Access groups (GID) ------------------------------------------------
  // Every /access-groups call needs sys_manage_buyer_group; /me/access needs
  // only a login.

  /// GET /access-groups?roleId= — every access group, or those made for
  /// [roleId], with their buyer ids, factory ids and members.
  Future<List<AccessGroup>> fetchAccessGroups({int? roleId}) async {
    final response = await _authorizedRequest(
      'GET',
      apiUri('/access-groups', {if (roleId != null) 'roleId': '$roleId'}),
    );
    return (_decodeOrThrow(response) as List<dynamic>? ?? const [])
        .map((e) => AccessGroup.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  /// GET /access-groups/options?roleId= — the roles a group can be made for,
  /// every buyer, every factory, and the users of [roleId] (none without
  /// one).
  Future<AccessGroupOptions> fetchAccessGroupOptions({int? roleId}) async {
    final response = await _authorizedRequest(
      'GET',
      apiUri('/access-groups/options', {
        if (roleId != null) 'roleId': '$roleId',
      }),
    );
    return AccessGroupOptions.fromJson(
      _decodeOrThrow(response) as Map<String, dynamic>,
    );
  }

  /// POST /access-groups — creates a group for [memberRoleId] and answers it
  /// with its GID. Every member must hold that role (422 otherwise).
  Future<AccessGroup> createAccessGroup({
    required String name,
    String description = '',
    required int memberRoleId,
    List<int> buyerIds = const [],
    List<int> factoryIds = const [],
    List<int> memberIds = const [],
  }) async {
    final response = await _authorizedRequest(
      'POST',
      apiUri('/access-groups'),
      headers: _jsonHeaders,
      body: jsonEncode({
        'name': name,
        'description': description,
        'memberRoleId': memberRoleId,
        'buyerIds': buyerIds,
        'factoryIds': factoryIds,
        'memberIds': memberIds,
      }),
    );
    return AccessGroup.fromJson(_decodeOrThrow(response) as Map<String, dynamic>);
  }

  /// PATCH /access-groups/:id — name, description or active state; a null
  /// leaves that field as it is. The group's role never changes.
  Future<AccessGroup> updateAccessGroup(
    int id, {
    String? name,
    String? description,
    bool? isActive,
  }) async {
    final response = await _authorizedRequest(
      'PATCH',
      apiUri('/access-groups/$id'),
      headers: _jsonHeaders,
      body: jsonEncode({
        'name': ?name,
        'description': ?description,
        'isActive': ?isActive,
      }),
    );
    return AccessGroup.fromJson(_decodeOrThrow(response) as Map<String, dynamic>);
  }

  /// PUT /access-groups/:id/buyers — replaces the group's buyers (an empty
  /// list clears them).
  Future<AccessGroup> saveAccessGroupBuyers(int id, List<int> buyerIds) async {
    final response = await _authorizedRequest(
      'PUT',
      apiUri('/access-groups/$id/buyers'),
      headers: _jsonHeaders,
      body: jsonEncode({'buyerIds': buyerIds}),
    );
    return AccessGroup.fromJson(_decodeOrThrow(response) as Map<String, dynamic>);
  }

  /// PUT /access-groups/:id/factories — replaces the group's factories (an
  /// empty list clears them).
  Future<AccessGroup> saveAccessGroupFactories(
    int id,
    List<int> factoryIds,
  ) async {
    final response = await _authorizedRequest(
      'PUT',
      apiUri('/access-groups/$id/factories'),
      headers: _jsonHeaders,
      body: jsonEncode({'factoryIds': factoryIds}),
    );
    return AccessGroup.fromJson(_decodeOrThrow(response) as Map<String, dynamic>);
  }

  /// PUT /access-groups/:id/members — replaces the group's members (an empty
  /// list clears them). Each must hold the group's role.
  Future<AccessGroup> saveAccessGroupMembers(int id, List<int> memberIds) async {
    final response = await _authorizedRequest(
      'PUT',
      apiUri('/access-groups/$id/members'),
      headers: _jsonHeaders,
      body: jsonEncode({'memberIds': memberIds}),
    );
    return AccessGroup.fromJson(_decodeOrThrow(response) as Map<String, dynamic>);
  }

  /// DELETE /access-groups/:id — its members become head again unless they
  /// are in another group.
  Future<void> deleteAccessGroup(int id) async {
    final response = await _authorizedRequest(
      'DELETE',
      apiUri('/access-groups/$id'),
    );
    if (response.statusCode != 204 && response.statusCode != 200) {
      _decodeOrThrow(response);
    }
  }

  /// GET /me/access — whether the signed-in user is head or partial and, if
  /// partial, their groups and the buyers and factories they are limited to.
  Future<MyAccess> fetchMyAccess() async {
    final response = await _authorizedRequest('GET', apiUri('/me/access'));
    return MyAccess.fromJson(_decodeOrThrow(response) as Map<String, dynamic>);
  }

  /// GET /users/:id/permissions — one user's permissions: their role's
  /// values and the codes set differently for them (User Permission page).
  /// Needs user:manage.
  Future<UserPermissions> fetchUserPermissions(int userId) async {
    final response = await _authorizedRequest(
      'GET',
      apiUri('/users/$userId/permissions'),
    );
    return UserPermissions.fromJson(
      _decodeOrThrow(response) as Map<String, dynamic>,
    );
  }

  /// PUT /users/:id/permissions — the permissions [userId] should have.
  /// backend2 keeps only the codes that differ from their role, so sending
  /// the role's values resets the user to their role. Answers the result.
  Future<UserPermissions> updateUserPermissions(
    int userId,
    List<RolePermissionSelection> permissions,
  ) async {
    final response = await _authorizedRequest(
      'PUT',
      apiUri('/users/$userId/permissions'),
      headers: _jsonHeaders,
      body: jsonEncode({
        'permissions': permissions.map((p) => p.toJson()).toList(),
      }),
    );
    return UserPermissions.fromJson(
      _decodeOrThrow(response) as Map<String, dynamic>,
    );
  }

  /// POST /users — an administrator creates a user with a password and a
  /// role. The account starts unverified; backend2 emails the user a
  /// verification link, and they can sign in once it is opened.
  Future<void> createUser({
    required String name,
    required String email,
    required String password,
    required String role,
  }) async {
    final response = await _authorizedRequest(
      'POST',
      apiUri('/users'),
      headers: _jsonHeaders,
      body: jsonEncode({
        'name': name,
        'email': email,
        'password': password,
        'role': role,
      }),
    );
    _decodeOrThrow(response);
  }

  /// DELETE /rbac/roles/:id — [role.version] goes out as `If-Match`.
  Future<void> deleteRole(Role role) async {
    final response = await _authorizedRequest(
      'DELETE',
      apiUri('/rbac/roles/${role.id}'),
      version: role.version,
    );
    if (response.statusCode != 204 && response.statusCode != 200) {
      _decodeOrThrow(response);
    }
  }

  /// GET /buyers/summary — the lightweight list for the Buyer index page.
  /// [buyerGroup]/[country] map straight onto the backend's optional
  /// ?buyerGroup=/?country= filters. [selectable] lists only the buyers an
  /// order may be booked against (Active and set up) — what the Order Book
  /// forms' buyer dropdowns offer.
  Future<List<BuyerSummary>> fetchSummaries({
    String? buyerGroup,
    String? country,
    bool selectable = false,
  }) async {
    final uri = apiUri('/buyers/summary', {
      if (buyerGroup != null && buyerGroup.isNotEmpty) 'buyerGroup': buyerGroup,
      if (country != null && country.isNotEmpty) 'country': country,
      if (selectable) 'selectable': 'true',
    });

    final response = await _authorizedRequest('GET', uri);
    final body = _decodeOrThrow(response);
    return (body as List)
        .map((e) => BuyerSummary.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  /// GET /buyers/:id/order-context — what booking an order for the buyer
  /// carries: its legal entity, bill-to and payer (the payer supplies the
  /// payment terms and carries the credit exposure), currencies and primary
  /// contacts, and whether the buyer may be booked against at all.
  Future<ClientOrderContext> fetchOrderContext(int buyerId) async {
    final response = await _authorizedRequest(
      'GET',
      apiUri('/buyers/$buyerId/order-context'),
    );
    return const ClientOrderContext().fromJson(
      _decodeOrThrow(response) as Map<String, dynamic>,
    );
  }

  /// GET /buyers/:id/costing-defaults — what a cost sheet takes from its
  /// buyer for one order (#1852): the payer's payment term for the
  /// order's factory, the Commercial + Finance and Buying Commission
  /// percentages from the buyer's other charges, and every charge that
  /// applies to the order's brand and factory.
  Future<BuyerCostingDefaults> fetchCostingDefaults(
    int buyerId, {
    String brand = '',
    String factory = '',
  }) async {
    final response = await _authorizedRequest(
      'GET',
      apiUri('/buyers/$buyerId/costing-defaults', {
        if (brand.trim().isNotEmpty) 'brand': brand.trim(),
        if (factory.trim().isNotEmpty) 'factory': factory.trim(),
      }),
    );
    return BuyerCostingDefaults.fromJson(
      _decodeOrThrow(response) as Map<String, dynamic>,
    );
  }

  /// GET /buyers/:id/nomination-picks — for each of [items] (a cost sheet
  /// section and category, e.g. ('trim', 'Zipper')), the supplier the
  /// buyer's Nominated items pick for a line of that [brand] (#1853), or,
  /// multiple nominated, the suppliers to pick from (#1853f). Cost Details'
  /// Add popups pre-fill Source and Developer Supplier from it.
  Future<List<BuyerNominationPick>> fetchNominationPicks(
    int buyerId, {
    String brand = '',
    required List<(String, String)> items,
  }) async {
    if (items.isEmpty) return const [];
    final response = await _authorizedRequest(
      'GET',
      apiUri('/buyers/$buyerId/nomination-picks', {
        if (brand.trim().isNotEmpty) 'brand': brand.trim(),
        'item': [for (final (section, category) in items) '$section:$category'],
      }),
    );
    final body = _decodeOrThrow(response) as Map<String, dynamic>;
    return [
      for (final e in (body['picks'] as List? ?? const []))
        if (e is Map<String, dynamic>) BuyerNominationPick.fromJson(e),
    ];
  }

  /// GET /buyers/:id/factory-approval: how [factory] (an order's factory)
  /// stands against the buyer's approved factories for an order of [brand]
  /// (#1854). Only a warning: nothing refuses the factory.
  Future<FactoryApproval> fetchFactoryApproval(
    int buyerId, {
    required String factory,
    String brand = '',
  }) async {
    final response = await _authorizedRequest(
      'GET',
      apiUri('/buyers/$buyerId/factory-approval', {
        'factory': factory,
        if (brand.trim().isNotEmpty) 'brand': brand.trim(),
      }),
    );
    return FactoryApproval.fromJson(
      _decodeOrThrow(response) as Map<String, dynamic>,
    );
  }

  /// GET /buyers/:id/nomination-changes: the buyer's nominated items
  /// change history, newest first (#1918).
  Future<List<BuyerNominationChange>> fetchBuyerNominationChanges(
    int buyerId,
  ) async {
    final response = await _authorizedRequest(
      'GET',
      apiUri('/buyers/$buyerId/nomination-changes'),
    );
    return [
      for (final e in (_decodeOrThrow(response) as List? ?? const []))
        if (e is Map<String, dynamic>) BuyerNominationChange.fromJson(e),
    ];
  }

  /// GET /buyers/:id/nomination-reviews: the open bids and issued PIs the
  /// buyer's nomination changes flagged, open ones first (#1918).
  Future<List<NominationReviewFlag>> fetchBuyerNominationReviews(
    int buyerId,
  ) async {
    final response = await _authorizedRequest(
      'GET',
      apiUri('/buyers/$buyerId/nomination-reviews'),
    );
    return [
      for (final e in (_decodeOrThrow(response) as List? ?? const []))
        if (e is Map<String, dynamic>) NominationReviewFlag.fromJson(e),
    ];
  }

  /// POST /buyers/:id/nomination-reviews/:flagId/review: marks a flag
  /// reviewed, with an optional [note]. Answers the flag as stored now.
  Future<NominationReviewFlag> reviewBuyerNominationFlag(
    int buyerId,
    int flagId, {
    String note = '',
  }) async {
    final response = await _authorizedRequest(
      'POST',
      apiUri('/buyers/$buyerId/nomination-reviews/$flagId/review'),
      headers: _jsonHeaders,
      body: jsonEncode({'note': note.trim()}),
    );
    return NominationReviewFlag.fromJson(
      _decodeOrThrow(response) as Map<String, dynamic>,
    );
  }

  /// GET /buyers/:id — full buyer detail with every child grid loaded, for
  /// the buyer edit screen.
  Future<Buyer> fetchBuyer(int id) async {
    final response = await _authorizedRequest('GET', apiUri('/buyers/$id'));
    return Buyer.fromJson(_decodeOrThrow(response) as Map<String, dynamic>);
  }

  /// POST /buyers — creates a buyer, submitting every child grid
  /// (brands, bank info, materials, ...) in one request. Returns the
  /// created buyer as saved (with its assigned id).
  Future<Buyer> createBuyer(Buyer buyer) async {
    final response = await _authorizedRequest(
      'POST',
      apiUri('/buyers'),
      headers: _jsonHeaders,
      body: jsonEncode(buyer.toJson()),
    );
    return Buyer.fromJson(_decodeOrThrow(response) as Map<String, dynamic>);
  }

  /// PUT /buyers/:id — full replace. Every child grid row the frontend
  /// still holds is kept; any row left out of [buyer] is deleted on the
  /// backend (backend2's replaceBuyerChildren) — so pass the buyer's
  /// complete current state, not a partial one.
  Future<Buyer> updateBuyer(Buyer buyer) async {
    final response = await _authorizedRequest(
      'PUT',
      apiUri('/buyers/${buyer.id}'),
      headers: _jsonHeaders,
      body: jsonEncode(buyer.toJson()),
      version: buyer.meta.version,
    );
    return Buyer.fromJson(_decodeOrThrow(response) as Map<String, dynamic>);
  }

  /// PATCH /buyers/:id — partial update of the buyer's own fields plus
  /// Documents/Settings, leaving every child grid untouched. Pass only the
  /// fields that changed; anything omitted stays as-is on the backend.
  ///
  /// [version] is the buyer's version as loaded; see [_authorizedRequest].
  Future<Buyer> patchBuyer(
    int id,
    Map<String, dynamic> changes, {
    int? version,
  }) async {
    final response = await _authorizedRequest(
      'PATCH',
      apiUri('/buyers/$id'),
      headers: _jsonHeaders,
      body: jsonEncode(changes),
      version: version,
    );
    return Buyer.fromJson(_decodeOrThrow(response) as Map<String, dynamic>);
  }

  /// DELETE /buyers/:id — soft-deletes the buyer (backend2's DeleteBuyer).
  Future<void> deleteBuyer(int id, {int? version}) async {
    final response = await _authorizedRequest(
      'DELETE',
      apiUri('/buyers/$id'),
      version: version,
    );
    if (response.statusCode != 204 && response.statusCode != 200) {
      _decodeOrThrow(response);
    }
  }

  /// POST /buyers. Retain the returned ID and version for subsequent saves.
  Future<Client> createClient(Client client) async {
    final response = await _authorizedRequest(
      'POST',
      apiUri('/buyers'),
      headers: _jsonHeaders,
      body: jsonEncode(client.toJson()),
    );
    return Client().fromJson(_decodeOrThrow(response) as Map<String, dynamic>);
  }

  /// GET /buyers/:id, as the buyer form's [Client] (every grid included).
  Future<Client> fetchClient(int id) async {
    final response = await _authorizedRequest('GET', apiUri('/buyers/$id'));
    return Client().fromJson(_decodeOrThrow(response) as Map<String, dynamic>);
  }

  /// PUT /buyers/:id, a full replace checked against [Client.version].
  /// Grid rows sent without their id are re-created and rows left out are
  /// deleted, so send the buyer's complete state (see
  /// AddBuyerNewPageState.buildClient).
  Future<Client> updateClient(Client client) async {
    final response = await _authorizedRequest(
      'PUT',
      apiUri('/buyers/${client.id}'),
      headers: _jsonHeaders,
      body: jsonEncode(client.toJson()),
      version: client.version,
    );
    return Client().fromJson(_decodeOrThrow(response) as Map<String, dynamic>);
  }

  /// POST /buyers/check-duplicates. Set request.id when editing a buyer.
  Future<ClientDuplicateResult> checkClientDuplicates(
    ClientDuplicateRequest request,
  ) async {
    final response = await _authorizedRequest(
      'POST',
      apiUri('/buyers/check-duplicates'),
      headers: _jsonHeaders,
      body: jsonEncode(request.toJson()),
    );
    return ClientDuplicateResult().fromJson(
      _decodeOrThrow(response) as Map<String, dynamic>,
    );
  }

  /// POST /buyers/:id/submit.
  Future<Client> submitClient(
    int id, {
    required int version,
    int approverId = 0,
  }) => _clientWorkflow(
    id,
    'submit',
    version,
    ClientDecisionRequest(approverId: approverId),
  );

  /// POST /buyers/:id/approve.
  Future<Client> approveClient(int id, {required int version}) =>
      _clientWorkflow(id, 'approve', version, const ClientDecisionRequest());

  /// POST /buyers/:id/return.
  Future<Client> returnClient(
    int id, {
    required int version,
    required String reason,
  }) => _clientWorkflow(
    id,
    'return',
    version,
    ClientDecisionRequest(reason: reason),
  );

  /// POST /buyers/:id/deactivate.
  Future<Client> deactivateClient(
    int id, {
    required int version,
    required String reason,
  }) => _clientWorkflow(
    id,
    'deactivate',
    version,
    ClientDecisionRequest(reason: reason),
  );

  /// POST /buyers/:id/reactivate.
  Future<Client> reactivateClient(int id, {required int version}) =>
      _clientWorkflow(id, 'reactivate', version, const ClientDecisionRequest());

  Future<Client> _clientWorkflow(
    int id,
    String action,
    int version,
    ClientDecisionRequest request,
  ) async {
    final response = await _authorizedRequest(
      'POST',
      apiUri('/buyers/$id/$action'),
      headers: _jsonHeaders,
      body: jsonEncode(request.toJson()),
      version: version,
    );
    return Client().fromJson(_decodeOrThrow(response) as Map<String, dynamic>);
  }

  /// The signed-in supplier's persistent notifications, including bid pauses.
  Future<Map<String, dynamic>> fetchMySupplierNotifications() async {
    final response = await _authorizedRequest(
      'GET',
      apiUri('/supplier-portal/notifications'),
    );
    return _decodeOrThrow(response) as Map<String, dynamic>;
  }

  Future<void> markMySupplierNotificationsRead() async {
    final response = await _authorizedRequest(
      'POST',
      apiUri('/supplier-portal/notifications/read'),
    );
    _decodeOrThrow(response);
  }

  /// GET /supplier-portal/me — the signed-in external supplier's own
  /// application (status, rejection reason and every grid included).
  Future<Supplier> fetchMySupplier() async {
    final response = await _authorizedRequest(
      'GET',
      apiUri('/supplier-portal/me'),
    );
    return Supplier.fromJson(_decodeOrThrow(response) as Map<String, dynamic>);
  }

  /// GET /supplier-portal/bids/waiting — bidding invitations for the
  /// signed-in supplier that have not been answered or opted out of.
  Future<List<Map<String, dynamic>>> fetchMyWaitingBids() async {
    final response = await _authorizedRequest(
      'GET',
      apiUri('/supplier-portal/bids/waiting'),
    );
    final body = _decodeOrThrow(response) as Map<String, dynamic>;
    return (body['items'] as List? ?? const [])
        .whereType<Map<String, dynamic>>()
        .toList();
  }

  /// GET /supplier-portal/bids/opted-out — bidding invitations the signed-in
  /// supplier has opted out of.
  Future<List<Map<String, dynamic>>> fetchMyOptedOutBids() async {
    final response = await _authorizedRequest(
      'GET',
      apiUri('/supplier-portal/bids/opted-out'),
    );
    final body = _decodeOrThrow(response) as Map<String, dynamic>;
    return (body['items'] as List? ?? const [])
        .whereType<Map<String, dynamic>>()
        .toList();
  }

  /// POST /supplier-portal/bids/:id/opt-out — declines this supplier's
  /// invitation. The backend accepts an optional reason and returns the
  /// updated bid detail.
  Future<Map<String, dynamic>> optOutOfMyBid(
    int eventId, {
    String reason = '',
  }) async {
    final response = await _authorizedRequest(
      'POST',
      apiUri('/supplier-portal/bids/$eventId/opt-out'),
      headers: _jsonHeaders,
      body: jsonEncode({'reason': reason.trim()}),
    );
    return _decodeOrThrow(response) as Map<String, dynamic>;
  }

  /// POST /supplier-portal/bids/:id/join — confirms that the signed-in
  /// supplier intends to participate, before a price offer is submitted.
  Future<Map<String, dynamic>> joinMyBid(int eventId) async {
    final response = await _authorizedRequest(
      'POST',
      apiUri('/supplier-portal/bids/$eventId/join'),
    );
    return _decodeOrThrow(response) as Map<String, dynamic>;
  }

  /// GET /supplier-portal/bids/active — live bidding events on which the
  /// signed-in supplier has submitted an offer.
  Future<List<Map<String, dynamic>>> fetchMyActiveBids() async {
    final response = await _authorizedRequest(
      'GET',
      apiUri('/supplier-portal/bids/active'),
    );
    final body = _decodeOrThrow(response) as Map<String, dynamic>;
    return (body['items'] as List? ?? const [])
        .whereType<Map<String, dynamic>>()
        .toList();
  }

  /// GET /supplier-portal/approved-prices — the signed-in supplier's Approved
  /// Price List: every CEO-approved bid that awarded it something, with its
  /// own price and quantity. Pages of up to 100 are fetched until all are in.
  Future<List<Map<String, dynamic>>> fetchMyApprovedPrices() async {
    const size = 100;
    final rows = <Map<String, dynamic>>[];
    var page = 1;
    while (true) {
      final response = await _authorizedRequest(
        'GET',
        apiUri('/supplier-portal/approved-prices', {
          'page': '$page',
          'pageSize': '$size',
        }),
      );
      final body = _decodeOrThrow(response) as Map<String, dynamic>;
      final items = (body['items'] as List? ?? const [])
          .whereType<Map<String, dynamic>>()
          .toList();
      rows.addAll(items);
      final total = (body['totalCount'] as num?)?.toInt() ?? rows.length;
      if (items.isEmpty || rows.length >= total) return rows;
      page++;
    }
  }

  /// GET /supplier-portal/bids/:id — one supplier-visible bid with its
  /// company, item specifications, ranking and allowed actions.
  Future<Map<String, dynamic>> fetchMyBid(int eventId) async {
    final response = await _authorizedRequest(
      'GET',
      apiUri('/supplier-portal/bids/$eventId'),
    );
    return _decodeOrThrow(response) as Map<String, dynamic>;
  }

  /// GET /supplier-portal/bids/:id/messages — this supplier's conversation
  /// with Source/Admin for one bidding invitation, newest first.
  Future<Map<String, dynamic>> fetchMyBidMessages(
    int eventId, {
    int limit = 50,
    String? cursor,
  }) async {
    final response = await _authorizedRequest(
      'GET',
      apiUri('/supplier-portal/bids/$eventId/messages', {
        'limit': '$limit',
        if (cursor != null && cursor.isNotEmpty) 'cursor': cursor,
      }),
    );
    return _decodeOrThrow(response) as Map<String, dynamic>;
  }

  /// POST /supplier-portal/bids/:id/messages — sends one message to the
  /// Source/Admin comment thread and records the same event in Activity.
  Future<Map<String, dynamic>> postMyBidMessage(
    int eventId,
    String message,
  ) async {
    final response = await _authorizedRequest(
      'POST',
      apiUri('/supplier-portal/bids/$eventId/messages'),
      headers: _jsonHeaders,
      body: jsonEncode({'message': message.trim()}),
    );
    return _decodeOrThrow(response) as Map<String, dynamic>;
  }

  /// The signed-in supplier's material bookings on listquery.
  static const myMaterialBookingsPath = '/supplier-portal/material-bookings';

  /// GET /supplier-portal/material-bookings/:id.
  Future<Map<String, dynamic>> fetchMyMaterialBooking(int id) async {
    final response = await _authorizedRequest(
      'GET',
      apiUri('$myMaterialBookingsPath/$id'),
    );
    return _decodeOrThrow(response) as Map<String, dynamic>;
  }

  /// POST /supplier-portal/material-bookings/:id/confirm, or /reject when a
  /// [rejectReason] is given. Returns the booking as it stands afterwards.
  Future<Map<String, dynamic>> answerMyMaterialBooking(
    int id, {
    String? rejectReason,
  }) async {
    final response = await _authorizedRequest(
      'POST',
      apiUri(
        '$myMaterialBookingsPath/$id/${rejectReason == null ? 'confirm' : 'reject'}',
      ),
      headers: _jsonHeaders,
      body: jsonEncode({'reason': ?rejectReason?.trim()}),
    );
    return _decodeOrThrow(response) as Map<String, dynamic>;
  }

  static const myPisPath = '/supplier-portal/pi-submissions';

  /// GET /supplier-portal/pi-submissions/bookings — the signed-in
  /// supplier's confirmed bookings that have no PI yet.
  Future<List<Map<String, dynamic>>> fetchMyPiBookings() async {
    final response = await _authorizedRequest(
      'GET',
      apiUri('$myPisPath/bookings'),
    );
    return (_decodeOrThrow(response) as List).cast<Map<String, dynamic>>();
  }

  /// GET /supplier-portal/pi-submissions/:id.
  Future<Map<String, dynamic>> fetchMyPi(int id) async {
    final response = await _authorizedRequest('GET', apiUri('$myPisPath/$id'));
    return _decodeOrThrow(response) as Map<String, dynamic>;
  }

  /// Saves [pi] as a new PI, or over draft [id]; its `submit` sends it.
  Future<Map<String, dynamic>> saveMyPi(
    Map<String, dynamic> pi, {
    int? id,
  }) async {
    final response = await _authorizedRequest(
      id == null ? 'POST' : 'PUT',
      apiUri(id == null ? myPisPath : '$myPisPath/$id'),
      headers: _jsonHeaders,
      body: jsonEncode(pi),
    );
    return _decodeOrThrow(response) as Map<String, dynamic>;
  }

  /// GET /supplier-pis/awaiting — what a supplier's PI can be entered for.
  /// With [piId] also what that PI is for, to correct it.
  Future<List<AwaitingPi>> fetchAwaitingPis({int? piId}) async {
    final response = await _authorizedRequest(
      'GET',
      apiUri('/supplier-pis/awaiting${piId == null ? '' : '?pi=$piId'}'),
    );
    return [
      for (final row in _decodeOrThrow(response) as List)
        AwaitingPi.fromJson(row as Map<String, dynamic>),
    ];
  }

  /// POST /supplier-pis — enters a PI received outside the supplier's portal.
  Future<Map<String, dynamic>> createSupplierPi(Map<String, dynamic> pi) async {
    final response = await _authorizedRequest(
      'POST',
      apiUri('/supplier-pis'),
      headers: _jsonHeaders,
      body: jsonEncode(pi),
    );
    return _decodeOrThrow(response) as Map<String, dynamic>;
  }

  /// PUT /supplier-pis/:id — corrects an entered PI that was returned, and
  /// submits it again.
  Future<Map<String, dynamic>> updateSupplierPi(
    int id,
    Map<String, dynamic> pi,
  ) async {
    final response = await _authorizedRequest(
      'PUT',
      apiUri('/supplier-pis/$id'),
      headers: _jsonHeaders,
      body: jsonEncode(pi),
    );
    return _decodeOrThrow(response) as Map<String, dynamic>;
  }

  /// GET /supplier-pis/approvals — the PIs waiting for the caller (Audit or
  /// the CEO), oldest first.
  Future<List<Map<String, dynamic>>> fetchPiApprovals() async {
    final response = await _authorizedRequest(
      'GET',
      apiUri('/supplier-pis/approvals'),
    );
    return (_decodeOrThrow(response) as List).cast<Map<String, dynamic>>();
  }

  /// POST /supplier-pis/:id/[path] — approves or returns a PI; [path] is the
  /// PI's approvePath or returnPath, [revision] the one the caller saw.
  Future<void> decideSupplierPi(
    int id,
    String path, {
    required int revision,
    String comment = '',
  }) async {
    final response = await _authorizedRequest(
      'POST',
      apiUri('/supplier-pis/$id/$path'),
      headers: _jsonHeaders,
      body: jsonEncode({'revision': revision, 'comment': comment}),
    );
    _decodeOrThrow(response);
  }

  /// GET /supplier-pis/:id — a submitted PI, for staff.
  Future<Map<String, dynamic>> fetchSupplierPi(int id) async {
    final response = await _authorizedRequest('GET', apiUri('/supplier-pis/$id'));
    return _decodeOrThrow(response) as Map<String, dynamic>;
  }

  /// PUT /supplier-portal/bids/:id/offer — joins a live bid for the first
  /// time, or replaces the signed-in supplier's existing unit price.
  Future<Map<String, dynamic>> putMyBidOffer(
    int eventId, {
    required double price,
    required String currency,
  }) async {
    final response = await _authorizedRequest(
      'PUT',
      apiUri('/supplier-portal/bids/$eventId/offer'),
      headers: _jsonHeaders,
      body: jsonEncode({
        'price': price,
        'currency': currency.trim().toUpperCase(),
      }),
    );
    return _decodeOrThrow(response) as Map<String, dynamic>;
  }

  /// DELETE /supplier-portal/bids/:id/offer — withdraws the signed-in
  /// supplier's current offer while leaving the invitation available so the
  /// supplier can join the bidding again later.
  Future<Map<String, dynamic>> withdrawMyBidOffer(int eventId) async {
    final response = await _authorizedRequest(
      'DELETE',
      apiUri('/supplier-portal/bids/$eventId/offer'),
    );
    return _decodeOrThrow(response) as Map<String, dynamic>;
  }

  /// PATCH /supplier-portal/me/general — the General Information step. Only
  /// the keys in [changes] are touched; 409 `application_locked` once the
  /// application is in review or active.
  Future<Supplier> patchMySupplierGeneral(Map<String, dynamic> changes) async {
    final response = await _authorizedRequest(
      'PATCH',
      apiUri('/supplier-portal/me/general'),
      headers: _jsonHeaders,
      body: jsonEncode(changes),
    );
    return Supplier.fromJson(_decodeOrThrow(response) as Map<String, dynamic>);
  }

  /// PUT /supplier-portal/me/commercial — the Commercial Information step,
  /// replaced as a whole: payment, bank, documents and the three grids.
  Future<Supplier> putMySupplierCommercial(Supplier supplier) async {
    final response = await _authorizedRequest(
      'PUT',
      apiUri('/supplier-portal/me/commercial'),
      headers: _jsonHeaders,
      body: jsonEncode({
        'payment': supplier.payment.toJson(),
        'bank': supplier.bank.toJson(),
        'documents': supplier.documents.toJson(),
        'businessConfigs': supplier.businessConfigs
            .map((e) => e.toJson())
            .toList(),
        'certifications': supplier.certifications
            .map((e) => e.toJson())
            .toList(),
        'nominations': supplier.nominations.map((e) => e.toJson()).toList(),
      }),
    );
    return Supplier.fromJson(_decodeOrThrow(response) as Map<String, dynamic>);
  }

  /// POST /supplier-portal/me/submit — sends the draft (or rejected)
  /// application in for review. 422 lists whatever is still missing.
  Future<Supplier> submitMySupplier() async {
    final response = await _authorizedRequest(
      'POST',
      apiUri('/supplier-portal/me/submit'),
    );
    return Supplier.fromJson(_decodeOrThrow(response) as Map<String, dynamic>);
  }

  List<SupplierBusinessConfigChange> _businessChanges(Object? body) => [
    for (final e in body as List? ?? const [])
      if (e is Map<String, dynamic>) SupplierBusinessConfigChange.fromJson(e),
  ];

  /// GET /supplier-portal/me/business-config-changes — the signed-in
  /// supplier's Business Configuration change requests, newest first.
  Future<List<SupplierBusinessConfigChange>> fetchMyBusinessConfigChanges() async {
    final response = await _authorizedRequest(
      'GET',
      apiUri('/supplier-portal/me/business-config-changes'),
    );
    return _businessChanges(_decodeOrThrow(response));
  }

  /// POST /supplier-portal/me/business-config-changes — asks to add, edit or
  /// delete one row ([action]: add / edit / delete; [configId] names the
  /// live row for an edit or delete). It waits on Source → Audit → CEO.
  Future<SupplierBusinessConfigChange> requestMyBusinessConfigChange({
    required String action,
    int? configId,
    SupplierBusinessConfig? row,
  }) async {
    final response = await _authorizedRequest(
      'POST',
      apiUri('/supplier-portal/me/business-config-changes'),
      headers: _jsonHeaders,
      body: jsonEncode({
        'action': action,
        'configId': ?configId,
        if (row != null) ...{
          'itemCategory': row.itemCategory,
          'itemSubCategory': row.itemSubCategory,
          'itemType': row.itemType,
          'itemName': row.itemName,
          'monthlyCapacityQty': row.monthlyCapacityQty,
          'unit': row.unit,
        },
      }),
    );
    return SupplierBusinessConfigChange.fromJson(
      _decodeOrThrow(response) as Map<String, dynamic>,
    );
  }

  /// DELETE /supplier-portal/me/business-config-changes/:id — withdraws a
  /// change Source hasn't reviewed yet, or hides a rejected one.
  Future<void> withdrawMyBusinessConfigChange(int id) async {
    final response = await _authorizedRequest(
      'DELETE',
      apiUri('/supplier-portal/me/business-config-changes/$id'),
    );
    _decodeOrThrow(response);
  }

  /// GET /suppliers/summary — the lightweight list for the Suppliers List
  /// page. The optional filters map onto the backend's query parameters;
  /// [itemIds] keeps the active suppliers dealing in those items' Item
  /// Category (the manual Add Supplier picker).
  Future<List<SupplierSummary>> fetchSupplierSummaries({
    String? status,
    String? country,
    String? supplierType,
    List<int>? itemIds,
  }) async {
    final uri = apiUri('/suppliers/summary', {
      if (status != null && status.isNotEmpty) 'status': status,
      if (country != null && country.isNotEmpty) 'country': country,
      if (supplierType != null && supplierType.isNotEmpty) 'type': supplierType,
      if (itemIds != null && itemIds.isNotEmpty) 'itemIds': itemIds.join(','),
    });
    final response = await _authorizedRequest('GET', uri);
    return (_decodeOrThrow(response) as List)
        .map((e) => SupplierSummary.fromJson(e as Map<String, dynamic>))
        .toList();
  }


  /// Sidebar badge: total row
Future<int> fetchScheduledBidCount() async {
  final page = await fetchListPage<BiddingEvent>(
    '/bidding-events/list',
    const ListQuery(
      page: 1,
      pageSize: 1,
      extra: {'status': biddingStatusScheduled},
    ),
    BiddingEvent.fromJson,
  );
  return page.totalCount;
}

  // ---- Server-side filtered lists (backend2/internal/platform/listquery) --
  //
  // Every list endpoint built on listquery answers the same three calls at
  // `<path>`, `<path>/values` and `<path>/export`, e.g. '/suppliers/list'.

  /// GET [path] — one page of the list, filtered/sorted/searched on the
  /// server over every row.
  Future<ListPage<T>> fetchListPage<T>(
    String path,
    ListQuery query,
    T Function(Map<String, dynamic>) item,
  ) async {
    final response =
        await _authorizedRequest('GET', apiUri(path, query.toParams()));
    return ListPage.fromJson(
      _decodeOrThrow(response) as Map<String, dynamic>,
      item,
    );
  }

  /// GET [path]/values — [column]'s distinct values with counts under every
  /// other filter of [query] (the filter popup's cascading value list).
  Future<ColumnValues> fetchListValues(
    String path,
    ListQuery query,
    String column, {
    String valueSearch = '',
    int? limit,
  }) async {
    final response = await _authorizedRequest(
      'GET',
      apiUri('$path/values', {
        ...query.toParams(paged: false),
        'column': column,
        if (valueSearch.trim().isNotEmpty) 'valueSearch': valueSearch.trim(),
        if (limit != null) 'limit': '$limit',
      }),
    );
    return ColumnValues.fromJson(
      _decodeOrThrow(response) as Map<String, dynamic>,
    );
  }

  /// GET [path]/export — every row matching [query], in its sort, as an
  /// .xlsx. [columns] are the column keys to export, in order (the table's
  /// visible columns); all of the list's columns when empty.
  Future<Uint8List> downloadListExcel(
    String path,
    ListQuery query, {
    List<String> columns = const [],
  }) async {
    final response = await _authorizedRequest(
      'GET',
      apiUri('$path/export', {
        ...query.toParams(paged: false),
        if (columns.isNotEmpty) 'columns': columns.join(','),
      }),
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      _decodeOrThrow(response);
    }
    return response.bodyBytes;
  }

  /// The Suppliers List on listquery: GET /suppliers/list (+ /values,
  /// /export). Column keys are SupplierSummary's JSON fields.
  static const supplierListPath = '/suppliers/list';

  Future<ListPage<SupplierSummary>> fetchSupplierList(ListQuery query) =>
      fetchListPage(supplierListPath, query, SupplierSummary.fromJson);

  /// The Materials Booking page on listquery: GET
  /// /materials-bookings/items/list (+ /values, /export).
  static const materialsBookingItemsPath = '/materials-bookings/items/list';

  /// Every bookable line the caller may see (the bulk booking page picks
  /// from all of them, not from one page).
  Future<List<MaterialsBookingItem>> fetchAllMaterialsBookingItems() async {
    final items = <MaterialsBookingItem>[];
    for (var page = 1; ; page++) {
      final result = await fetchListPage(
        materialsBookingItemsPath,
        ListQuery(page: page, pageSize: 100),
        MaterialsBookingItem.fromJson,
      );
      items.addAll(result.items);
      if (result.items.isEmpty || items.length >= result.totalCount) {
        return items;
      }
    }
  }

  /// GET /materials-bookings/items/:itemId — one line with its approved
  /// suppliers and every booking made against it.
  Future<MaterialsBookingItem> fetchMaterialsBookingItem(int itemId) async {
    final response = await _authorizedRequest(
      'GET',
      apiUri('/materials-bookings/items/$itemId'),
    );
    return MaterialsBookingItem.fromJson(
      _decodeOrThrow(response) as Map<String, dynamic>,
    );
  }

  /// POST /materials-bookings — books [qty] of a line with one of its
  /// approved suppliers, at the approved price. Returns the line's row as
  /// it stands afterwards, bookings included.
  Future<MaterialsBookingItem> createMaterialsBooking({
    required int itemId,
    required int supplierId,
    required double qty,
    required MaterialsBookingTerms terms,
  }) async {
    final response = await _authorizedRequest(
      'POST',
      apiUri('/materials-bookings'),
      headers: _jsonHeaders,
      body: jsonEncode({
        'itemId': itemId,
        'supplierId': supplierId,
        'qty': qty,
        ...terms.toJson(),
      }),
    );
    final body = _decodeOrThrow(response) as Map<String, dynamic>;
    return MaterialsBookingItem.fromJson(body['item'] as Map<String, dynamic>);
  }

  /// GET /suppliers/:id — full supplier detail with every grid loaded.
  Future<Supplier> fetchSupplier(int id) async {
    final response = await _authorizedRequest('GET', apiUri('/suppliers/$id'));
    return Supplier.fromJson(_decodeOrThrow(response) as Map<String, dynamic>);
  }

  /// GET /suppliers/:id/insights — persisted bidding, award and engagement
  /// data used by the staff Supplier Details page.
  Future<SupplierInsights> fetchSupplierInsights(int id) async {
    final response = await _authorizedRequest(
      'GET',
      apiUri('/suppliers/$id/insights'),
    );
    return SupplierInsights.fromJson(
      _decodeOrThrow(response) as Map<String, dynamic>,
    );
  }

  /// GET /suppliers/:id/buyer-nominations: the buyers' Nominated items rows
  /// naming the supplier (each single or multiple nominated), and the
  /// nominations it declared itself that aren't linked to a buyer yet.
  Future<SupplierBuyerNominations> fetchSupplierBuyerNominations(int id) async {
    final response = await _authorizedRequest(
      'GET',
      apiUri('/suppliers/$id/buyer-nominations'),
    );
    return SupplierBuyerNominations.fromJson(
      _decodeOrThrow(response) as Map<String, dynamic>,
    );
  }

  /// PUT /suppliers/:id/buyer-nominations: [rows] become the supplier's
  /// nominations across buyers (the buyers' Nominated items rows); stored
  /// rows left out are removed. Answers the list as stored now.
  Future<SupplierBuyerNominations> saveSupplierBuyerNominations(
    int id,
    List<SupplierBuyerNominationInput> rows,
  ) async {
    final response = await _authorizedRequest(
      'PUT',
      apiUri('/suppliers/$id/buyer-nominations'),
      headers: _jsonHeaders,
      body: jsonEncode({
        'nominations': [for (final row in rows) row.toJson()],
      }),
    );
    return SupplierBuyerNominations.fromJson(
      _decodeOrThrow(response) as Map<String, dynamic>,
    );
  }

  /// POST /suppliers/check-taken — which of the name, email and phone number
  /// another supplier already has; empty when all are free. [id] is the
  /// supplier being edited, 0 for a new one. A blank value is not checked.
  Future<List<BuyerFieldError>> checkSupplierTaken({
    int id = 0,
    String supplierName = '',
    String email = '',
    String phoneCountryCode = '',
    String phoneNumber = '',
  }) async {
    final response = await _authorizedRequest(
      'POST',
      apiUri('/suppliers/check-taken'),
      headers: _jsonHeaders,
      body: jsonEncode({
        'id': id,
        'supplierName': supplierName,
        'email': email,
        'phoneCountryCode': phoneCountryCode,
        'phoneNumber': phoneNumber,
      }),
    );
    final body = _decodeOrThrow(response) as Map<String, dynamic>;
    return [
      for (final error in body['errors'] as List? ?? const [])
        BuyerFieldError.fromJson(error as Map<String, dynamic>),
    ];
  }

  /// POST /suppliers — creates a supplier with its three grids (business
  /// configs, certifications, nominations) in one request. Needs the
  /// supplier:write permission. Returns the supplier as saved.
  Future<Supplier> createSupplier(Supplier supplier) async {
    final response = await _authorizedRequest(
      'POST',
      apiUri('/suppliers'),
      headers: _jsonHeaders,
      body: jsonEncode(supplier.toJson()),
    );
    return Supplier.fromJson(_decodeOrThrow(response) as Map<String, dynamic>);
  }

  /// PUT /suppliers/:id — full replace; any grid row left out of [supplier]
  /// is deleted on the backend, so pass the complete current state.
  Future<Supplier> updateSupplier(Supplier supplier) async {
    final response = await _authorizedRequest(
      'PUT',
      apiUri('/suppliers/${supplier.id}'),
      headers: _jsonHeaders,
      body: jsonEncode(supplier.toJson()),
      version: supplier.meta.version,
    );
    return Supplier.fromJson(_decodeOrThrow(response) as Map<String, dynamic>);
  }

  /// PATCH /suppliers/:id — partial update of the supplier's own fields and
  /// its payment/bank/documents blocks; grids are left untouched (e.g.
  /// `{'status': supplierAddStatus}` submits a draft).
  Future<Supplier> patchSupplier(
    int id,
    Map<String, dynamic> changes, {
    int? version,
  }) async {
    final response = await _authorizedRequest(
      'PATCH',
      apiUri('/suppliers/$id'),
      headers: _jsonHeaders,
      body: jsonEncode(changes),
      version: version,
    );
    return Supplier.fromJson(_decodeOrThrow(response) as Map<String, dynamic>);
  }

  /// POST /suppliers/:id/source-review — a Source user's decision on a
  /// submitted external supplier: accept moves it to
  /// [supplierSourceVerifiedStatus] and opens it to Audit; reject sends it back to the supplier
  /// with [comment] as the reason ([supplierRejectedStatus]). [comment] is
  /// required to reject.
  Future<Supplier> sourceReviewSupplier(
    int id, {
    required bool accept,
    String comment = '',
  }) async {
    final response = await _authorizedRequest(
      'POST',
      apiUri('/suppliers/$id/source-review'),
      headers: _jsonHeaders,
      body: jsonEncode({
        'decision': accept ? 'accept' : 'reject',
        'comment': comment,
      }),
    );
    return Supplier.fromJson(_decodeOrThrow(response) as Map<String, dynamic>);
  }

  /// POST /suppliers/:id/send-for-approval — an Audit user's check: a
  /// pending internal supplier, or a pending external one Source accepted,
  /// becomes
  /// [supplierSentForApprovalStatus].
  Future<Supplier> sendSupplierForApproval(int id) async {
    final response = await _authorizedRequest(
      'POST',
      apiUri('/suppliers/$id/send-for-approval'),
    );
    return Supplier.fromJson(_decodeOrThrow(response) as Map<String, dynamic>);
  }

  /// POST /suppliers/:id/final-approve — the CEO's approval: a supplier
  /// sent for approval becomes [supplierActiveStatus].
  Future<Supplier> finalApproveSupplier(int id) async {
    final response = await _authorizedRequest(
      'POST',
      apiUri('/suppliers/$id/final-approve'),
    );
    return Supplier.fromJson(_decodeOrThrow(response) as Map<String, dynamic>);
  }

  /// GET /suppliers/:id/business-config-changes — the supplier's own
  /// Business Configuration change requests and their trail, newest first.
  Future<List<SupplierBusinessConfigChange>> fetchSupplierBusinessConfigChanges(
    int supplierId,
  ) async {
    final response = await _authorizedRequest(
      'GET',
      apiUri('/suppliers/$supplierId/business-config-changes'),
    );
    return _businessChanges(_decodeOrThrow(response));
  }

  /// POST /suppliers/:id/business-config-changes/review — Source, Audit or
  /// the CEO approves or rejects ([comment] required) the changes [ids]
  /// waiting on their step; the CEO's approval applies them. Returns every
  /// change again.
  Future<List<SupplierBusinessConfigChange>> reviewSupplierBusinessConfigChanges(
    int supplierId,
    List<int> ids, {
    required bool approve,
    String comment = '',
  }) async {
    final response = await _authorizedRequest(
      'POST',
      apiUri('/suppliers/$supplierId/business-config-changes/review'),
      headers: _jsonHeaders,
      body: jsonEncode({
        'ids': ids,
        'decision': approve ? 'approve' : 'reject',
        'comment': comment,
      }),
    );
    return _businessChanges(_decodeOrThrow(response));
  }

  /// POST /suppliers/:id/portal-invite — emails an approved internal
  /// supplier its supplier-portal "Set your password" link (or a new one).
  /// Needs supplier:write.
  Future<Supplier> sendSupplierPortalInvite(int id) async {
    final response = await _authorizedRequest(
      'POST',
      apiUri('/suppliers/$id/portal-invite'),
    );
    return Supplier.fromJson(_decodeOrThrow(response) as Map<String, dynamic>);
  }

  /// DELETE /suppliers/:id — soft-deletes the supplier. Needs the
  /// supplier:delete permission.
  Future<void> deleteSupplier(int id, {int? version}) async {
    final response = await _authorizedRequest(
      'DELETE',
      apiUri('/suppliers/$id'),
      version: version,
    );
    if (response.statusCode != 204 && response.statusCode != 200) {
      _decodeOrThrow(response);
    }
  }

  // ── SAP (backend2 controllers/sap_controller.go) ──────────────────────

  /// GET /sap/bom — one page of the Bill of Materials, newest first,
  /// searched by material, plant and component.
  Future<SapPage<SapBom>> fetchSapBom({
    int page = 1,
    int pageSize = 50,
    String search = '',
  }) => _fetchSapPage(SapDataKind.bom, page, pageSize, search, SapBom.fromJson);

  /// GET /sap/material-master-list — one page of the MM List in
  /// material-code order, searched by code, group, category, type and
  /// construction; [section] ("trim" / "packing" / "mis") and [filters]
  /// narrow it. [filters] is keyed by the backend's filter parameter
  /// (materialCode, section, group, category, type, uom) and keeps rows
  /// whose column is one of the values. [sort] (one of those parameters)
  /// orders by that column, [ascending] or not; code order without it.
  Future<SapPage<MaterialMasterRow>> fetchSapMaterialMasterList({
    int page = 1,
    int pageSize = 50,
    String search = '',
    String? section,
    Map<String, Set<String>> filters = const {},
    String? sort,
    bool ascending = true,
  }) => _fetchSapPage(
    SapDataKind.materialList,
    page,
    pageSize,
    search,
    MaterialMasterRow.fromJson,
    extra: {
      if (section != null && section.isNotEmpty) 'section': section,
      ..._sapFilterParams(filters, sort, ascending),
    },
  );

  /// [filters] as repeated query parameters (empty sets left out), plus
  /// the sort.
  static Map<String, Object> _sapFilterParams(
    Map<String, Set<String>> filters,
    String? sort,
    bool ascending,
  ) => {
    for (final e in filters.entries)
      if (e.value.isNotEmpty) e.key: e.value.toList(),
    'sort': ?sort,
    if (sort != null && !ascending) 'order': 'desc',
  };

  /// GET /sap/material-master-list/filter-values — each filterable MM List
  /// column's distinct values, sorted, keyed by its filter parameter.
  Future<Map<String, List<String>>> fetchSapMaterialMasterListFilterValues()
  async {
    final response = await _authorizedRequest(
      'GET',
      apiUri('${SapDataKind.materialList.path}/filter-values'),
    );
    final body = _decodeOrThrow(response) as Map<String, dynamic>;
    return {
      for (final e in body.entries)
        e.key: [
          for (final v in (e.value as List? ?? const [])) '$v',
        ],
    };
  }

  /// GET /sap/material-master-list/export — the MM List rows matching
  /// [search] and [filters] (every page) as an .xlsx in the upload's
  /// layout, so it can be edited and uploaded again.
  Future<Uint8List> downloadSapMaterialMasterListExcel({
    String search = '',
    Map<String, Set<String>> filters = const {},
    String? sort,
    bool ascending = true,
  }) async {
    final response = await _authorizedRequest(
      'GET',
      apiUri('${SapDataKind.materialList.path}/export', {
        if (search.trim().isNotEmpty) 'search': search.trim(),
        ..._sapFilterParams(filters, sort, ascending),
      }),
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      _decodeOrThrow(response);
    }
    return response.bodyBytes;
  }

  Future<SapPage<T>> _fetchSapPage<T>(
    SapDataKind kind,
    int page,
    int pageSize,
    String search,
    T Function(Map<String, dynamic>) item, {
    Map<String, Object> extra = const {},
  }) async {
    final response = await _authorizedRequest(
      'GET',
      apiUri(kind.path, {
        'page': '$page',
        'pageSize': '$pageSize',
        if (search.trim().isNotEmpty) 'search': search.trim(),
        ...extra,
      }),
    );
    return SapPage.fromJson(
      _decodeOrThrow(response) as Map<String, dynamic>,
      item,
    );
  }

  /// POST /sap/bom/upload or /sap/material-master-list/upload — imports one
  /// Excel sheet (.xlsx, at most 10 MB) and returns what it inserted,
  /// updated and skipped. Material List uploads add new codes and skip duplicates.
  Future<SapImportResult> uploadSapExcel(
    SapDataKind kind,
    List<int> fileBytes,
    String fileName, {
    bool preview = false,
  }) async {
    final token = await AuthStorage.accessToken;
    final request =
        http.MultipartRequest(
            'POST',
            apiUri('${kind.path}/upload', preview ? {'preview': 'true'} : null),
          )
          ..headers.addAll({
            if (token != null) 'Authorization': 'Bearer $token',
          })
          ..files.add(
            http.MultipartFile.fromBytes('file', fileBytes, filename: fileName),
          );
    final response = await http.Response.fromStream(
      await _client.send(request),
    );
    return SapImportResult.fromJson(
      _decodeOrThrow(response) as Map<String, dynamic>,
    );
  }

  /// PUT /sap/material-master-list/:id — updates one material master row.
  Future<void> updateSapMaterialMasterRow(MaterialMasterRow row) async {
    final response = await _authorizedRequest(
      'PUT',
      apiUri('/sap/material-master-list/${row.id}'),
      headers: _jsonHeaders,
      body: jsonEncode({
        'materialCode': row.materialCode,
        'section': row.section,
        'groupName': row.groupName,
        'category': row.category,
        'type': row.type,
        'construction': row.construction,
        'uom': row.uom,
        'mergedCodes': row.mergedCodes,
      }),
    );
    if (response.statusCode != 204) _decodeOrThrow(response);
  }

  /// DELETE /sap/bom/:id or /sap/material-master-list/:id.
  Future<void> deleteSapRow(SapDataKind kind, int id) async {
    final response = await _authorizedRequest(
      'DELETE',
      apiUri('${kind.path}/$id'),
    );
    if (response.statusCode != 204 && response.statusCode != 200) {
      _decodeOrThrow(response);
    }
  }

  /// DELETE /sap/bom?confirm=true — deletes every BOM row; returns how many.
  /// The material list has no "delete all" (an upload replaces it), so the
  /// SAP Data page only offers this on the BOM tab.
  Future<int> clearSapData(SapDataKind kind) async {
    final response = await _authorizedRequest(
      'DELETE',
      apiUri(kind.path, {'confirm': 'true'}),
    );
    final body = _decodeOrThrow(response) as Map<String, dynamic>;
    return (body['deleted'] as num?)?.toInt() ?? 0;
  }

  /// GET /material-requests — newest first, optionally one status and a
  /// search over material, description and requester.
  Future<List<MaterialRequest>> fetchMaterialRequests({
    String? status,
    String search = '',
  }) async {
    final response = await _authorizedRequest(
      'GET',
      apiUri('/material-requests', {
        if (status != null && status.isNotEmpty) 'status': status,
        if (search.trim().isNotEmpty) 'search': search.trim(),
      }),
    );
    return (_decodeOrThrow(response) as List)
        .map((e) => MaterialRequest.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  /// POST /material-requests — adds a pending request.
  Future<MaterialRequest> createMaterialRequest({
    required String material,
    String materialDescription = '',
    int quantity = 0,
  }) async {
    final response = await _authorizedRequest(
      'POST',
      apiUri('/material-requests'),
      headers: _jsonHeaders,
      body: jsonEncode({
        'material': material,
        'materialDescription': materialDescription,
        'quantity': quantity,
      }),
    );
    return MaterialRequest.fromJson(
      _decodeOrThrow(response) as Map<String, dynamic>,
    );
  }

  /// POST /material-requests/:id/approve — adds [material] to the Material
  /// Master and marks the request approved, in one step.
  Future<MaterialRequest> approveMaterialRequest(
    int id,
    SapMaterial material,
  ) async {
    final response = await _authorizedRequest(
      'POST',
      apiUri('/material-requests/$id/approve'),
      headers: _jsonHeaders,
      body: jsonEncode(material.toApprovalJson()),
    );
    return MaterialRequest.fromJson(
      _decodeOrThrow(response) as Map<String, dynamic>,
    );
  }

  /// POST /material-requests/trim-category — asks the SAP team to add
  /// [category] (with [type] and [construction]) to [section]'s part of the
  /// material master list: "trim" (Stitching Trims), "packing" (Finishing
  /// & Packing Trims) or "mis" (Value Addition). Throws when it is already
  /// there or already requested.
  Future<MaterialRequest> requestTrimCategory({
    required String category,
    String type = '',
    String construction = '',
    String note = '',
    String section = 'trim',
  }) async {
    final response = await _authorizedRequest(
      'POST',
      apiUri('/material-requests/trim-category'),
      headers: _jsonHeaders,
      body: jsonEncode({
        'category': category,
        'type': type,
        'construction': construction,
        'note': note,
        'section': section,
      }),
    );
    return MaterialRequest.fromJson(
      _decodeOrThrow(response) as Map<String, dynamic>,
    );
  }

  /// POST /material-requests/:id/approve for a trim-category request: adds
  /// the row (as corrected here) to the Trims Material Master.
  Future<MaterialRequest> approveTrimCategoryRequest(
    int id, {
    required String category,
    String type = '',
    String construction = '',
  }) async {
    final response = await _authorizedRequest(
      'POST',
      apiUri('/material-requests/$id/approve'),
      headers: _jsonHeaders,
      body: jsonEncode({
        'category': category,
        'type': type,
        'construction': construction,
      }),
    );
    return MaterialRequest.fromJson(
      _decodeOrThrow(response) as Map<String, dynamic>,
    );
  }

  /// POST /material-requests/:id/reject — [reason] is required.
  Future<MaterialRequest> rejectMaterialRequest(int id, String reason) async {
    final response = await _authorizedRequest(
      'POST',
      apiUri('/material-requests/$id/reject'),
      headers: _jsonHeaders,
      body: jsonEncode({'reason': reason}),
    );
    return MaterialRequest.fromJson(
      _decodeOrThrow(response) as Map<String, dynamic>,
    );
  }

  // ── Procurement Dashboard (backend2
  // controllers/procurement_dashboard_controller.go) ────────────────────

  /// GET /procurement/dashboard — the dashboard's stat cards, Procurement
  /// Timeline, upcoming releases and consolidation opportunities, counted
  /// server-side over the whole company, and the days its date filter can
  /// choose from (`dateOptions`). [factory] and [dates] (the date filter,
  /// see `ExcelDateFilterValue.toQuery`) narrow every part; [search]
  /// narrows the releases and the opportunities.
  Future<ProcurementDashboard> fetchProcurementDashboard({
    String? factory,
    String? dates,
    String search = '',
  }) async {
    final response = await _authorizedRequest(
      'GET',
      apiUri('/procurement/dashboard', {
        if (factory != null && factory.isNotEmpty) 'factory': factory,
        if (dates != null && dates.isNotEmpty) 'dates': dates,
        if (search.trim().isNotEmpty) 'search': search.trim(),
      }),
    );
    return ProcurementDashboard.fromJson(
      _decodeOrThrow(response) as Map<String, dynamic>,
    );
  }

  // ── Sourcing (backend2 controllers/item_group_controller.go) ──────────

  /// GET /uns-pool — one page of the USN Pool: lines of CEO-approved cost
  /// sheets not in a group or bidding event yet, each with its suggested
  /// group. [ids] keeps only those lines (Launch Bidding's picked USNs);
  /// [dates] keeps lines whose PCD date is selected; [tabSearch] (the
  /// Procurement Dashboard's tab-table search) narrows on top of [search].
  Future<SapPage<UnsLine>> fetchUnsPool({
    int page = 1,
    int pageSize = 20,
    String search = '',
    String tabSearch = '',
    String? factory,
    String? dates,
    List<int>? ids,

    /// Only the lines taken out of a group (Item's Groups' top table).
    bool removedFromGroup = false,
  }) async {
    final response = await _authorizedRequest(
      'GET',
      apiUri('/uns-pool', {
        'page': '$page',
        'pageSize': '$pageSize',
        if (search.trim().isNotEmpty) 'search': search.trim(),
        if (tabSearch.trim().isNotEmpty) 'tabSearch': tabSearch.trim(),
        if (factory != null && factory.isNotEmpty) 'factory': factory,
        if (dates != null && dates.isNotEmpty) 'dates': dates,
        if (ids != null) 'ids': ids.join(','),
        if (removedFromGroup) 'removedFromGroup': 'true',
      }),
    );
    return SapPage.fromJson(
      _decodeOrThrow(response) as Map<String, dynamic>,
      UnsLine.fromJson,
    );
  }

  /// GET /uns-pool/:itemId/status — the line's Status popup: every field
  /// of its sourcing spec with the item's value.
  /// [byCategory]: the category's own Add-popup fields (every page but the
  /// USN Pool, which keeps its Status popup).
  Future<UnsStatusDetail> fetchUnsStatus(
    int itemId, {
    bool byCategory = false,
  }) async {
    final response = await _authorizedRequest(
      'GET',
      apiUri(
        '/uns-pool/$itemId/status',
        byCategory ? {'view': 'category'} : null,
      ),
    );
    return UnsStatusDetail.fromJson(
      _decodeOrThrow(response) as Map<String, dynamic>,
    );
  }

  /// POST /uns-pool/:itemId/verify-request — asks the merchandiser to
  /// verify this nominated USN. The item's status becomes "verified", so
  /// the line leaves the pool and becomes the merchandiser's open task.
  Future<void> requestUnsVerify(int itemId) async {
    final response = await _authorizedRequest(
      'POST',
      apiUri('/uns-pool/$itemId/verify-request'),
    );
    _decodeOrThrow(response);
  }

  /// Marks a pool item as queried and sends it to the merchandiser while
  /// keeping it visible in the UNS Pool.
  Future<void> requestUnsQuery(
    int itemId, {
    bool reopenCompleted = false,
  }) async {
    var response = await _authorizedRequest(
      'POST',
      apiUri('/uns-pool/$itemId/query'),
    );
    // backend2 currently reports every previously verified item as
    // `already_requested`, including a completed query. When the UI is
    // deliberately asking the next question, clear that completed marker
    // and create the new merchant task. Do not swallow any other conflict.
    if (reopenCompleted && response.statusCode == 409) {
      Object? decoded;
      try {
        decoded = jsonDecode(response.body);
      } catch (_) {
        decoded = null;
      }
      final error = decoded is Map<String, dynamic> ? decoded['error'] : null;
      final code = error is Map<String, dynamic> ? error['code'] : null;
      if (code == 'already_requested') {
        await cancelUnsVerify(itemId);
        response = await _authorizedRequest(
          'POST',
          apiUri('/uns-pool/$itemId/query'),
        );
      }
    }
    _decodeOrThrow(response);
  }

  /// Saves values for blank fields on an open UNS query.
  Future<void> updateUnsQueryFields(
    int itemId,
    Map<String, String> fields,
  ) async {
    final response = await _authorizedRequest(
      'PATCH',
      apiUri('/uns-verifications/$itemId/fields'),
      headers: _jsonHeaders,
      body: jsonEncode({'fields': fields}),
    );
    _decodeOrThrow(response);
  }

  /// DELETE /uns-pool/:itemId/verify-request — withdraws the request; the
  /// USN returns to the pool.
  Future<void> cancelUnsVerify(int itemId) async {
    final response = await _authorizedRequest(
      'DELETE',
      apiUri('/uns-pool/$itemId/verify-request'),
    );
    _decodeOrThrow(response);
  }

  /// POST /uns-verifications/:itemId/verify — the merchandiser's answer:
  /// the USN is verified. Its status goes back to what it was and it
  /// returns to the UNS Pool, marked verified.
  Future<void> confirmUnsVerify(
    int itemId, {
    bool recoverMissingQuery = false,
  }) async {
    var response = await _authorizedRequest(
      'POST',
      apiUri('/uns-verifications/$itemId/verify'),
    );
    // A comment can already exist while an older completed verification
    // marker keeps the item out of the active merchant-task state. Repair
    // only that precise conflict, then retry completion once.
    if (recoverMissingQuery && response.statusCode == 409) {
      Object? decoded;
      try {
        decoded = jsonDecode(response.body);
      } catch (_) {
        decoded = null;
      }
      final error = decoded is Map<String, dynamic> ? decoded['error'] : null;
      final code = error is Map<String, dynamic> ? error['code'] : null;
      if (code == 'not_waiting') {
        await requestUnsQuery(itemId, reopenCompleted: true);
        response = await _authorizedRequest(
          'POST',
          apiUri('/uns-verifications/$itemId/verify'),
        );
      }
    }
    _decodeOrThrow(response);
  }

  /// GET /uns-verifications — the USNs waiting on the merchandiser, the
  /// longest-waiting first: the dashboard's "UNS Verification" open tasks.
  /// With [queriedOnly], the USNs with an unanswered query instead.
  Future<SapPage<UnsVerifyTask>> fetchUnsVerifications({
    bool queriedOnly = false,
    int page = 1,
    int pageSize = 20,
    String search = '',
    String? factory,
  }) async {
    final response = await _authorizedRequest(
      'GET',
      apiUri('/uns-verifications', {
        if (queriedOnly) 'queriedOnly': 'true',
        'page': '$page',
        'pageSize': '$pageSize',
        if (search.trim().isNotEmpty) 'search': search.trim(),
        if (factory != null && factory.isNotEmpty) 'factory': factory,
      }),
    );
    return SapPage.fromJson(
      _decodeOrThrow(response) as Map<String, dynamic>,
      UnsVerifyTask.fromJson,
    );
  }

  /// POST /uns-pool/:itemId/add-to-group — the USN joins the open group of
  /// its category and item name, which is created when there is none.
  Future<GroupedUns> addUnsToGroup(int itemId) async {
    final response = await _authorizedRequest(
      'POST',
      apiUri('/uns-pool/$itemId/add-to-group'),
    );
    return GroupedUns.fromJson(
      _decodeOrThrow(response) as Map<String, dynamic>,
    );
  }

  /// GET /uns-pool/:itemId/matching-groups — for a single nominated USN
  /// ("Next"): the open groups of its item it may go with, and whether it
  /// may start the item's group instead.
  Future<MatchingGroups> fetchMatchingGroups(int itemId) async {
    final response = await _authorizedRequest(
      'GET',
      apiUri('/uns-pool/$itemId/matching-groups'),
    );
    return MatchingGroups.fromJson(
      _decodeOrThrow(response) as Map<String, dynamic>,
    );
  }

  /// GET /item-groups — one page of open groups (newest first) with their
  /// lines. [ids] keeps only those groups; [dates] keeps groups holding a
  /// line whose PCD date is selected; [tabSearch] (the Procurement
  /// Dashboard's tab-table search) narrows on top of [search].
  Future<SapPage<ItemGroup>> fetchItemGroups({
    int page = 1,
    int pageSize = 4,
    String search = '',
    String tabSearch = '',
    String? factory,
    String? dates,
    List<int>? ids,
  }) async {
    final response = await _authorizedRequest(
      'GET',
      apiUri('/item-groups', {
        'page': '$page',
        'pageSize': '$pageSize',
        if (ids != null) 'ids': ids.join(','),
        if (search.trim().isNotEmpty) 'search': search.trim(),
        if (tabSearch.trim().isNotEmpty) 'tabSearch': tabSearch.trim(),
        if (factory != null && factory.isNotEmpty) 'factory': factory,
        if (dates != null && dates.isNotEmpty) 'dates': dates,
      }),
    );
    return SapPage.fromJson(
      _decodeOrThrow(response) as Map<String, dynamic>,
      ItemGroup.fromJson,
    );
  }

  /// GET /item-groups/:id/suggestions — pool lines that fit the group.
  Future<SapPage<UnsLine>> fetchGroupSuggestions(
    int groupId, {
    int page = 1,
    int pageSize = 20,
  }) async {
    final response = await _authorizedRequest(
      'GET',
      apiUri('/item-groups/$groupId/suggestions', {
        'page': '$page',
        'pageSize': '$pageSize',
      }),
    );
    return SapPage.fromJson(
      _decodeOrThrow(response) as Map<String, dynamic>,
      UnsLine.fromJson,
    );
  }

  /// GET /item-groups/:id/suggestions?scope=all — the group's "Add Item"
  /// list: every pending pool line of the group's category, best matches
  /// first, narrowed by [search].
  Future<SapPage<GroupCandidate>> fetchGroupCandidates(
    int groupId, {
    int page = 1,
    int pageSize = 20,
    String search = '',
  }) async {
    final response = await _authorizedRequest(
      'GET',
      apiUri('/item-groups/$groupId/suggestions', {
        'scope': 'all',
        'page': '$page',
        'pageSize': '$pageSize',
        if (search.trim().isNotEmpty) 'search': search.trim(),
      }),
    );
    return SapPage.fromJson(
      _decodeOrThrow(response) as Map<String, dynamic>,
      GroupCandidate.fromJson,
    );
  }

  /// POST /item-groups/:id/items — a fitting pool line joins the group.
  /// [force] adds one that doesn't fit (after Sourcing confirmed what
  /// differs); it is still refused when counted in another unit.
  Future<GroupedUns> addItemToGroup(
    int groupId,
    int itemId, {
    bool force = false,
  }) async {
    final response = await _authorizedRequest(
      'POST',
      apiUri('/item-groups/$groupId/items'),
      headers: _jsonHeaders,
      body: jsonEncode({'itemId': itemId, if (force) 'force': true}),
    );
    return GroupedUns.fromJson(
      _decodeOrThrow(response) as Map<String, dynamic>,
    );
  }

  /// DELETE /item-groups/:id/items/:itemId — the line goes back to the
  /// pool; returns true when that emptied (and so removed) the group.
  Future<bool> removeItemFromGroup(int groupId, int itemId) async {
    final response = await _authorizedRequest(
      'DELETE',
      apiUri('/item-groups/$groupId/items/$itemId'),
    );
    final body = _decodeOrThrow(response) as Map<String, dynamic>;
    return body['groupDeleted'] == true;
  }

  // ── Launch Bidding (backend2 controllers/bidding_event_controller.go) ──

  BiddingEvent _biddingEvent(http.Response response) =>
      BiddingEvent.fromJson(_decodeOrThrow(response) as Map<String, dynamic>);

  /// POST /bidding-events — saves picked pool USNs ([itemIds]) and groups
  /// ([groupIds]) as a bidding event: [action] is [biddingActionDraft],
  /// [biddingActionSchedule] (with [startAt]) or [biddingActionLaunch].
  /// Saving reserves the lines: they leave the pool and the groups lock.
  Future<BiddingEvent> createBiddingEvent({
    required String source,
    List<int> itemIds = const [],
    List<int> groupIds = const [],
    required double targetPrice,
    required String currency,
    required int biddingDays,
    required String action,
    DateTime? startAt,
    List<int> inviteSupplierIds = const [],
  }) async {
    final response = await _authorizedRequest(
      'POST',
      apiUri('/bidding-events'),
      headers: _jsonHeaders,
      body: jsonEncode({
        'source': source,
        'itemIds': itemIds,
        'groupIds': groupIds,
        'targetPrice': targetPrice,
        'currency': currency,
        'biddingDays': biddingDays,
        'action': action,
        if (startAt != null) 'startAt': startAt.toUtc().toIso8601String(),
        if (inviteSupplierIds.isNotEmpty)
          'inviteSupplierIds': inviteSupplierIds,
      }),
    );
    return _biddingEvent(response);
  }

  /// GET /bidding-events — one page of events (newest first), without their
  /// lines; [statuses] narrows by status, [factory] to bids holding a line
  /// of that factory, [dates] to bids starting or ending on a selected day;
  /// [tabSearch] (the Procurement Dashboard's tab-table search) narrows on
  /// top of [search].
  Future<SapPage<BiddingEvent>> fetchBiddingEvents({
    int page = 1,
    int pageSize = 20,
    List<String> statuses = const [],
    String search = '',
    String tabSearch = '',
    String? factory,
    String? dates,
  }) async {
    final response = await _authorizedRequest(
      'GET',
      apiUri('/bidding-events', {
        'page': '$page',
        'pageSize': '$pageSize',
        if (statuses.isNotEmpty) 'status': statuses.join(','),
        if (search.trim().isNotEmpty) 'search': search.trim(),
        if (tabSearch.trim().isNotEmpty) 'tabSearch': tabSearch.trim(),
        if (factory != null && factory.isNotEmpty) 'factory': factory,
        if (dates != null && dates.isNotEmpty) 'dates': dates,
      }),
    );
    return SapPage.fromJson(
      _decodeOrThrow(response) as Map<String, dynamic>,
      BiddingEvent.fromJson,
    );
  }

  /// GET /bidding-events/:id — the event with its lines.
  Future<BiddingEvent> fetchBiddingEvent(int id) async {
    final response = await _authorizedRequest(
      'GET',
      apiUri('/bidding-events/$id'),
    );
    return _biddingEvent(response);
  }

  /// PUT /bidding-events/:id — edits a draft or scheduled event: the
  /// settings given, a new [startAt] for a scheduled one, and
  /// [removeItemIds] put back in the pool.
  Future<BiddingEvent> updateBiddingEvent(
    int id, {
    double? targetPrice,
    String? currency,
    int? biddingDays,
    DateTime? startAt,
    List<int> removeItemIds = const [],
  }) async {
    final response = await _authorizedRequest(
      'PUT',
      apiUri('/bidding-events/$id'),
      headers: _jsonHeaders,
      body: jsonEncode({
        'targetPrice': ?targetPrice,
        'currency': ?currency,
        'biddingDays': ?biddingDays,
        if (startAt != null) 'startAt': startAt.toUtc().toIso8601String(),
        if (removeItemIds.isNotEmpty) 'removeItemIds': removeItemIds,
      }),
    );
    return _biddingEvent(response);
  }

  /// POST /bidding-events/:id/schedule — schedules a draft (or reschedules)
  /// to start at [startAt].
  Future<BiddingEvent> scheduleBiddingEvent(int id, DateTime startAt) async {
    final response = await _authorizedRequest(
      'POST',
      apiUri('/bidding-events/$id/schedule'),
      headers: _jsonHeaders,
      body: jsonEncode({'startAt': startAt.toUtc().toIso8601String()}),
    );
    return _biddingEvent(response);
  }

  /// POST /bidding-events/:id/launch — a draft or scheduled event goes live
  /// now.
  Future<BiddingEvent> launchBiddingEvent(int id) async {
    final response = await _authorizedRequest(
      'POST',
      apiUri('/bidding-events/$id/launch'),
    );
    return _biddingEvent(response);
  }

  /// POST /bidding-events/:id/relaunch — "Re-Bid Now": a closed bid whose
  /// quotation is not approved goes back to draft as the same event — same
  /// bidding id, lines and suppliers — and is answered, to open on Launch
  /// Bidding. Needs `src_manage_bid`; a 409 comes back when the bid is not
  /// closed or its quotation is approved.
  ///
  /// [comment] is the CEO's re-bid note ("Add a note"), kept on the bid and
  /// shown on its Quotation Overview.
  Future<BiddingEvent> relaunchBiddingEvent(
    int eventId, {
    String comment = '',
  }) async {
    final response = await _authorizedRequest(
      'POST',
      apiUri('/bidding-events/$eventId/relaunch'),
      headers: _jsonHeaders,
      body: jsonEncode({'comment': comment}),
    );
    return _biddingEvent(response);
  }

  /// POST /bidding-events/:id/cancel — cancels the event and puts its lines
  /// back.
  Future<BiddingEvent> cancelBiddingEvent(int id) async {
    final response = await _authorizedRequest(
      'POST',
      apiUri('/bidding-events/$id/cancel'),
    );
    return _biddingEvent(response);
  }

  /// POST /bidding-events/:id/close — closes a live event now: status
  /// becomes "closed" and end_at is set to the current time.
  Future<BiddingEvent> closeBiddingEvent(int id) async {
    final response = await _authorizedRequest(
      'POST',
      apiUri('/bidding-events/$id/close'),
    );
    return _biddingEvent(response);
  }

  /// DELETE /bidding-events/:id — removes a draft and puts its lines back.
  Future<void> deleteBiddingEvent(int id) async {
    final response = await _authorizedRequest(
      'DELETE',
      apiUri('/bidding-events/$id'),
    );
    _decodeOrThrow(response);
  }

  // ── Active Bidding details (backend2 controllers/bidding_details_controller.go,
  //    backend2/docs/bidding-details.md) ───────────────────────────────────

  /// GET /bidding-events/:id/details — everything the Active Bidding
  /// details page shows: the summary cards, the ranked supplier bids, the
  /// invited suppliers, the item × supplier price matrix and the price
  /// trend, all computed server-side.
  Future<BiddingDetails> fetchBiddingDetails(int eventId) async {
    final response = await _authorizedRequest(
      'GET',
      apiUri('/bidding-events/$eventId/details'),
    );
    return BiddingDetails.fromJson(
      _decodeOrThrow(response) as Map<String, dynamic>,
    );
  }

  /// GET /bidding-events/:id/quotation — a closed bid's quotation detail: the
  /// bid's details plus its offers, cost sheets, the quotation (null before
  /// the first save) and `actions` (what the signed-in user may do next).
  Future<Map<String, dynamic>> fetchBidQuotation(int eventId) async {
    final response = await _authorizedRequest(
      'GET',
      apiUri('/bidding-events/$eventId/quotation'),
    );
    return _decodeOrThrow(response) as Map<String, dynamic>;
  }

  /// POST /bidding-events/:id/quotation/submit — saves [awards] (`itemId`,
  /// `supplierId`, `offerId`, `qty`, `approvedPrice`) and sends the quotation
  /// on: to Audit, or straight to the CEO with [skipAudit]. Answers the
  /// refreshed quotation detail.
  Future<Map<String, dynamic>> submitBidQuotation(
    int eventId,
    List<Map<String, Object?>> awards, {
    bool skipAudit = false,
  }) async {
    final response = await _authorizedRequest(
      'POST',
      apiUri('/bidding-events/$eventId/quotation/submit'),
      headers: _jsonHeaders,
      body: jsonEncode({'awards': awards, if (skipAudit) 'skipAudit': true}),
    );
    return _decodeOrThrow(response) as Map<String, dynamic>;
  }

  /// POST /bid-quotations/:id/audit/approve — Audit approves a quotation that
  /// is waiting for Audit; it moves on to the CEO. Needs `pq_audit_approve`;
  /// a 409 comes back when it is not with Audit.
  Future<Map<String, dynamic>> auditApproveBidQuotation(int quotationId) async {
    final response = await _authorizedRequest(
      'POST',
      apiUri('/bid-quotations/$quotationId/audit/approve'),
      headers: _jsonHeaders,
      body: jsonEncode(<String, Object?>{}),
    );
    return _decodeOrThrow(response) as Map<String, dynamic>;
  }

  /// POST /bid-quotations/:id/ceo/approve — the CEO approves a quotation that
  /// is waiting for the CEO; it moves to the Approved Quotation List. Needs
  /// `pq_ceo_approve`; a 409 comes back when it is not with the CEO.
  Future<Map<String, dynamic>> ceoApproveBidQuotation(
    int quotationId, {
    List<int>? supplierIds,
    bool lowestPricePerItem = false,
  }) async {
    final response = await _authorizedRequest(
      'POST',
      apiUri('/bid-quotations/$quotationId/ceo/approve'),
      headers: _jsonHeaders,
      body: jsonEncode(<String, Object?>{
        'supplierIds': ?supplierIds,
        if (lowestPricePerItem) 'lowestPricePerItem': true,
      }),
    );
    return _decodeOrThrow(response) as Map<String, dynamic>;
  }

  /// POST /bidding-events/:id/pause — "Bid Off": freezes a live event's
  /// deadline and refuses offer changes until it resumes. Needs
  /// `sourcing:bid.write`; a 409 comes back when the event is not live or
  /// is already paused.
  Future<BiddingEvent> pauseBiddingEvent(int eventId) async {
    final response = await _authorizedRequest(
      'POST',
      apiUri('/bidding-events/$eventId/pause'),
    );
    return _biddingEvent(response);
  }

  /// POST /bidding-events/:id/resume — "Bid On": restarts a paused event
  /// and moves its deadline out by however long it was paused.
  Future<BiddingEvent> resumeBiddingEvent(int eventId) async {
    final response = await _authorizedRequest(
      'POST',
      apiUri('/bidding-events/$eventId/resume'),
    );
    return _biddingEvent(response);
  }

  /// Every invites call answers the event's invited suppliers.
  List<BiddingInvite> _biddingInvites(http.Response response) =>
      ((_decodeOrThrow(response) as Map<String, dynamic>)['items'] as List? ??
              const [])
          .whereType<Map<String, dynamic>>()
          .map(BiddingInvite.fromJson)
          .toList();

  /// GET /bidding-events/:id/invites — the event's invited suppliers.
  Future<List<BiddingInvite>> fetchBiddingInvites(int eventId) async {
    final response = await _authorizedRequest(
      'GET',
      apiUri('/bidding-events/$eventId/invites'),
    );
    return _biddingInvites(response);
  }

  /// POST /bidding-events/:id/invites — invites [supplierIds] by hand
  /// (1-50; already-invited suppliers are skipped).
  Future<List<BiddingInvite>> addBiddingInvites(
    int eventId,
    List<int> supplierIds,
  ) async {
    final response = await _authorizedRequest(
      'POST',
      apiUri('/bidding-events/$eventId/invites'),
      headers: _jsonHeaders,
      body: jsonEncode({'supplierIds': supplierIds}),
    );
    return _biddingInvites(response);
  }

  /// DELETE /bidding-events/:id/invites/:supplierId — takes an invite
  /// back; refused with a 409 while the supplier has offers.
  Future<List<BiddingInvite>> deleteBiddingInvite(
    int eventId,
    int supplierId,
  ) async {
    final response = await _authorizedRequest(
      'DELETE',
      apiUri('/bidding-events/$eventId/invites/$supplierId'),
    );
    return _biddingInvites(response);
  }

  /// Every offers call answers the event's offers, priced and ranked.
  List<BiddingOffer> _biddingOffers(http.Response response) =>
      ((_decodeOrThrow(response) as Map<String, dynamic>)['items'] as List? ??
              const [])
          .whereType<Map<String, dynamic>>()
          .map(BiddingOffer.fromJson)
          .toList();

  /// GET /bidding-events/:id/offers — the event's supplier offers.
  Future<List<BiddingOffer>> fetchBiddingOffers(int eventId) async {
    final response = await _authorizedRequest(
      'GET',
      apiUri('/bidding-events/$eventId/offers'),
    );
    return _biddingOffers(response);
  }

  /// GET /bidding-events/:id/supplier-suggestions — Launch Bidding's "System
  /// Suggest Suppliers" popup: the suppliers used for the event's items
  /// before ([SupplierSuggestions.repeat]) and one page of every active
  /// supplier. [search] filters both by name; [page] / [pageSize] page `all`.
  Future<SupplierSuggestions> fetchSupplierSuggestions(
    int eventId, {
    String search = '',
    int page = 1,
    int pageSize = 50,
  }) async {
    final response = await _authorizedRequest(
      'GET',
      apiUri('/bidding-events/$eventId/supplier-suggestions', {
        'page': '$page',
        'pageSize': '$pageSize',
        if (search.trim().isNotEmpty) 'search': search.trim(),
      }),
    );
    return SupplierSuggestions.fromJson(
      _decodeOrThrow(response) as Map<String, dynamic>,
    );
  }

  /// GET /item-groups/:id/supplier-suggestions — the same popup for a group
  /// that is not a bid yet: the suggestions come from the group's USNs, and
  /// nobody is marked invited (there is no event to invite to).
  Future<SupplierSuggestions> fetchGroupSupplierSuggestions(
    int groupId, {
    String search = '',
    int page = 1,
    int pageSize = 50,
  }) async {
    final response = await _authorizedRequest(
      'GET',
      apiUri('/item-groups/$groupId/supplier-suggestions', {
        'page': '$page',
        'pageSize': '$pageSize',
        if (search.trim().isNotEmpty) 'search': search.trim(),
      }),
    );
    return SupplierSuggestions.fromJson(
      _decodeOrThrow(response) as Map<String, dynamic>,
    );
  }

  /// GET /uns-pool/:id/supplier-suggestions — the same popup for one pool USN
  /// that is not a bid yet (Launch Bidding opened from the USN Pool).
  Future<SupplierSuggestions> fetchUnsSupplierSuggestions(
    int itemId, {
    String search = '',
    int page = 1,
    int pageSize = 50,
  }) async {
    final response = await _authorizedRequest(
      'GET',
      apiUri('/uns-pool/$itemId/supplier-suggestions', {
        'page': '$page',
        'pageSize': '$pageSize',
        if (search.trim().isNotEmpty) 'search': search.trim(),
      }),
    );
    return SupplierSuggestions.fromJson(
      _decodeOrThrow(response) as Map<String, dynamic>,
    );
  }

  /// GET /bid-quotations/complete — the Complete Bid List: closed bids whose
  /// quotation is not approved yet, latest first. Filtering and paging run on
  /// the server; [category] is a filter option's value, [search] matches the
  /// quotation no., the event code or an item name, [factory] keeps bids
  /// holding a line of that factory and [dates] bids completed on a
  /// selected day; [tabSearch] (the Procurement Dashboard's tab-table
  /// search) narrows on top of [search].
  Future<BidQuotationList> fetchCompleteBids({
    String category = '',
    String buyer = '',
    String style = '',
    String search = '',
    String tabSearch = '',
    String? factory,
    String? dates,
    int page = 1,
    int pageSize = 25,
  }) => _fetchBidQuotations(
    '/bid-quotations/complete',
    category: category,
    buyer: buyer,
    style: style,
    search: search,
    tabSearch: tabSearch,
    factory: factory,
    dates: dates,
    page: page,
    pageSize: pageSize,
  );

  /// GET /bid-quotations/approved — the Approved Quotation List: approved
  /// quotations, latest approved first. Same filters and paging as
  /// [fetchCompleteBids]; [dates] keeps quotations approved, or bids
  /// completed, on a selected day.
  Future<BidQuotationList> fetchApprovedQuotations({
    String category = '',
    String buyer = '',
    String style = '',
    String search = '',
    String tabSearch = '',
    String? factory,
    String? dates,
    int page = 1,
    int pageSize = 25,
  }) => _fetchBidQuotations(
    '/bid-quotations/approved',
    category: category,
    buyer: buyer,
    style: style,
    search: search,
    tabSearch: tabSearch,
    factory: factory,
    dates: dates,
    page: page,
    pageSize: pageSize,
  );

  Future<BidQuotationList> _fetchBidQuotations(
    String path, {
    required String category,
    required String buyer,
    required String style,
    required String search,
    String tabSearch = '',
    String? factory,
    String? dates,
    required int page,
    required int pageSize,
  }) async {
    final response = await _authorizedRequest(
      'GET',
      apiUri(path, {
        'page': '$page',
        'pageSize': '$pageSize',
        if (category.isNotEmpty) 'category': category,
        if (buyer.isNotEmpty) 'buyer': buyer,
        if (style.isNotEmpty) 'style': style,
        if (search.trim().isNotEmpty) 'search': search.trim(),
        if (tabSearch.trim().isNotEmpty) 'tabSearch': tabSearch.trim(),
        if (factory != null && factory.isNotEmpty) 'factory': factory,
        if (dates != null && dates.isNotEmpty) 'dates': dates,
      }),
    );
    return BidQuotationList.fromJson(
      _decodeOrThrow(response) as Map<String, dynamic>,
    );
  }

  /// GET /awarded-bids — the Awarded List: only bids whose quotation the CEO
  /// approved, latest approved first. Search and paging run on the server.
  Future<AwardedBidList> fetchAwardedBids({
    String search = '',
    int page = 1,
    int pageSize = 25,
  }) async {
    final response = await _authorizedRequest(
      'GET',
      apiUri('/awarded-bids', {
        'page': '$page',
        'pageSize': '$pageSize',
        if (search.trim().isNotEmpty) 'search': search.trim(),
      }),
    );
    return AwardedBidList.fromJson(
      _decodeOrThrow(response) as Map<String, dynamic>,
    );
  }

  /// GET /awarded-bids/:id — the Awarded Details page of the CEO-approved bid
  /// with event id [eventId]; a bid that is not approved is a 404.
  Future<AwardedBidDetail> fetchAwardedBid(int eventId) async {
    final response = await _authorizedRequest(
      'GET',
      apiUri('/awarded-bids/$eventId'),
    );
    return AwardedBidDetail.fromJson(
      _decodeOrThrow(response) as Map<String, dynamic>,
    );
  }

  /// POST /bidding-events/:id/offers — the Add Supplier popup's rows; all
  /// are saved, or none.
  Future<List<BiddingOffer>> addBiddingOffers(
    int eventId,
    List<BiddingOfferInput> offers,
  ) async {
    final response = await _authorizedRequest(
      'POST',
      apiUri('/bidding-events/$eventId/offers'),
      headers: _jsonHeaders,
      body: jsonEncode({
        'offers': [for (final o in offers) o.toJson()],
      }),
    );
    return _biddingOffers(response);
  }

  /// PUT /bidding-events/:id/offers/:offerId — edits one offer.
  Future<List<BiddingOffer>> updateBiddingOffer(
    int eventId,
    int offerId,
    BiddingOfferInput offer,
  ) async {
    final response = await _authorizedRequest(
      'PUT',
      apiUri('/bidding-events/$eventId/offers/$offerId'),
      headers: _jsonHeaders,
      body: jsonEncode(offer.toJson()),
    );
    return _biddingOffers(response);
  }

  /// DELETE /bidding-events/:id/offers/:offerId.
  Future<List<BiddingOffer>> deleteBiddingOffer(
    int eventId,
    int offerId,
  ) async {
    final response = await _authorizedRequest(
      'DELETE',
      apiUri('/bidding-events/$eventId/offers/$offerId'),
    );
    return _biddingOffers(response);
  }

  /// GET /item-group-offers?ids= — the suppliers added to groups on Item's
  /// Groups before they are bid, priced and ranked, by group id. They sit on
  /// the group (no bid is made) and join the bid when it is saved.
  Future<Map<int, List<BiddingOffer>>> fetchGroupOffers(
    List<int> groupIds,
  ) async {
    if (groupIds.isEmpty) return const {};
    final response = await _authorizedRequest(
      'GET',
      apiUri('/item-group-offers', {'ids': groupIds.join(',')}),
    );
    final groups =
        (_decodeOrThrow(response) as Map<String, dynamic>)['groups']
            as Map<String, dynamic>? ??
        const {};
    return {
      for (final entry in groups.entries)
        if (int.tryParse(entry.key) != null)
          int.parse(entry.key): [
            for (final o in (entry.value as List? ?? const []))
              if (o is Map<String, dynamic>) BiddingOffer.fromJson(o),
          ],
    };
  }

  /// POST /item-groups/:id/offers — Add Supplier on a group: the rows are saved
  /// on the group, all or none. Answers the group's offers.
  Future<List<BiddingOffer>> addGroupOffers(
    int groupId,
    List<BiddingOfferInput> offers,
  ) async {
    final response = await _authorizedRequest(
      'POST',
      apiUri('/item-groups/$groupId/offers'),
      headers: _jsonHeaders,
      body: jsonEncode({
        'offers': [for (final o in offers) o.toJson()],
      }),
    );
    return _biddingOffers(response);
  }

  /// PUT /item-groups/:id/offers/:offerId — edits one of a group's offers.
  Future<List<BiddingOffer>> updateGroupOffer(
    int groupId,
    int offerId,
    BiddingOfferInput offer,
  ) async {
    final response = await _authorizedRequest(
      'PUT',
      apiUri('/item-groups/$groupId/offers/$offerId'),
      headers: _jsonHeaders,
      body: jsonEncode(offer.toJson()),
    );
    return _biddingOffers(response);
  }

  /// DELETE /item-groups/:id/offers/:offerId.
  Future<List<BiddingOffer>> deleteGroupOffer(int groupId, int offerId) async {
    final response = await _authorizedRequest(
      'DELETE',
      apiUri('/item-groups/$groupId/offers/$offerId'),
    );
    return _biddingOffers(response);
  }

  /// GET /item-held-offers?ids= — the suppliers a cancelled bid left on these
  /// pool USNs. They stay until deleted, and the next bid made with the USN
  /// takes them over.
  Future<List<BiddingOffer>> fetchHeldOffers(List<int> itemIds) async {
    if (itemIds.isEmpty) return const [];
    final response = await _authorizedRequest(
      'GET',
      apiUri('/item-held-offers', {'ids': itemIds.join(',')}),
    );
    return _biddingOffers(response);
  }

  /// DELETE /item-held-offers/:offerId — removes a held supplier for good.
  Future<void> deleteHeldOffer(int offerId) async {
    final response = await _authorizedRequest(
      'DELETE',
      apiUri('/item-held-offers/$offerId'),
    );
    _decodeOrThrow(response);
  }

  /// GET /me — the signed-in user's role permission codes (see
  /// PermissionService), or null when the server sends none.
  Future<List<String>?> fetchMyPermissions() async {
    final response = await _authorizedRequest('GET', apiUri('/me'));
    if (response.statusCode != 200) return null;
    final body = jsonDecode(response.body);
    return body is Map<String, dynamic> ? permissionCodesFrom(body) : null;
  }

  /// GET /material-master-list?section= — the Trims Material Master rows of
  /// one cost sheet section ("trim", "packing" or "mis" for Value Addition).
  Future<TrimMasterList> fetchMaterialMasterList(String section) async {
    final response = await _authorizedRequest(
      'GET',
      apiUri('/material-master-list', {'section': section}),
    );
    return TrimMasterList([
      for (final e in _decodeOrThrow(response) as List)
        if (e is Map<String, dynamic>) MaterialMasterRow.fromJson(e),
    ]);
  }

  /// GET /business-item-names?category= (staff) or, with [portal], GET
  /// /supplier-portal/business-item-names?category= — the item names cost
  /// sheets already use in section [category] ("mis" Value Addition,
  /// "other" Other Charge): Business Configuration's sub-category choices
  /// for those sections.
  Future<List<String>> fetchBusinessItemNames(
    String category, {
    bool portal = false,
  }) async {
    final response = await _authorizedRequest(
      'GET',
      apiUri(
        portal
            ? '/supplier-portal/business-item-names'
            : '/business-item-names',
        {'category': category},
      ),
    );
    return [
      for (final e in _decodeOrThrow(response) as List)
        if (e is String && e.trim().isNotEmpty) e,
    ];
  }

  /// GET /supplier-portal/material-master-list?section= — the same rows as
  /// [fetchMaterialMasterList], for a signed-in supplier (the staff route
  /// refuses the supplier role): the portal's Business Configuration
  /// sub-categories for the trim and Value Addition sections.
  Future<TrimMasterList> fetchPortalMaterialMasterList(String section) async {
    final response = await _authorizedRequest(
      'GET',
      apiUri('/supplier-portal/material-master-list', {'section': section}),
    );
    return TrimMasterList([
      for (final e in _decodeOrThrow(response) as List)
        if (e is Map<String, dynamic>) MaterialMasterRow.fromJson(e),
    ]);
  }

  /// GET /factories — the list for the Company List page.
  Future<List<Factory>> fetchFactories() async {
    final response = await _authorizedRequest('GET', apiUri('/factories'));
    final body = _decodeOrThrowFactory(response);
    return (body as List)
        .map((e) => Factory.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  /// GET /factories/:id.
  Future<Factory> fetchFactory(int id) async {
    final response = await _authorizedRequest('GET', apiUri('/factories/$id'));
    return Factory.fromJson(
      _decodeOrThrowFactory(response) as Map<String, dynamic>,
    );
  }

  /// POST /factories — backs the "Add Company" dialog (full name, short
  /// name and address). Returns the created factory with its assigned id.
  Future<Factory> createFactory({
    required String fullName,
    required String shortName,
    required String address,
  }) async {
    final response = await _authorizedRequest(
      'POST',
      apiUri('/factories'),
      headers: _jsonHeaders,
      body: jsonEncode({
        'fullName': fullName,
        'shortName': shortName,
        'address': address,
      }),
    );
    return Factory.fromJson(
      _decodeOrThrowFactory(response) as Map<String, dynamic>,
    );
  }

  /// PATCH /factories/:id — partial update; only the fields present in
  /// [changes] are changed on the backend.
  Future<Factory> patchFactory(int id, Map<String, dynamic> changes) async {
    final response = await _authorizedRequest(
      'PATCH',
      apiUri('/factories/$id'),
      headers: _jsonHeaders,
      body: jsonEncode(changes),
    );
    return Factory.fromJson(
      _decodeOrThrowFactory(response) as Map<String, dynamic>,
    );
  }

  /// DELETE /factories/:id — soft-deletes the factory (backend2's
  /// DeleteFactory).
  Future<void> deleteFactory(int id) async {
    final response = await _authorizedRequest(
      'DELETE',
      apiUri('/factories/$id'),
    );
    if (response.statusCode != 204 && response.statusCode != 200) {
      _decodeOrThrowFactory(response);
    }
  }

  /// GET /efficiencies — every Assemble Range row, lowest SMV band first.
  Future<List<EfficiencyReqModel>> fetchEfficiencies() async {
    final response = await _authorizedRequest('GET', apiUri('/efficiencies'));
    final body = _decodeOrThrowEfficiency(response);
    return (body as List)
        .map((e) => EfficiencyReqModel.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  /// POST /efficiencies when [efficiency] has no id yet, otherwise
  /// PUT /efficiencies/:id. Returns the row as stored by the backend.
  Future<EfficiencyReqModel> saveEfficiency(
    EfficiencyReqModel efficiency,
  ) async {
    final id = efficiency.id;
    final response = await _authorizedRequest(
      id == null ? 'POST' : 'PUT',
      apiUri(id == null ? '/efficiencies' : '/efficiencies/$id'),
      headers: _jsonHeaders,
      body: jsonEncode(efficiency.toJson()),
    );
    return EfficiencyReqModel.fromJson(
      _decodeOrThrowEfficiency(response) as Map<String, dynamic>,
    );
  }

  /// DELETE /efficiencies/:id — soft-deletes the row.
  Future<void> deleteEfficiency(int id) async {
    final response = await _authorizedRequest(
      'DELETE',
      apiUri('/efficiencies/$id'),
    );
    if (response.statusCode != 204 && response.statusCode != 200) {
      _decodeOrThrowEfficiency(response);
    }
  }

  /// GET /efficiency-other — the Efficiency page's "Other Data" (latest row), or an
  /// empty [EfficiencyOther] when none has been added yet.
  Future<EfficiencyOther> fetchEfficiencyOther() async {
    final response = await _authorizedRequest(
      'GET',
      apiUri('/efficiency-other'),
    );
    final body = _decodeOrThrowEfficiency(response);
    final rows = body as List;
    if (rows.isEmpty) return const EfficiencyOther();
    return EfficiencyOther.fromJson(rows.last as Map<String, dynamic>);
  }

  /// POST /efficiency-other when [efficiencyOther] has no id yet, otherwise PUT /efficiency-other/:id.
  /// Returns the row as stored by the backend.
  Future<EfficiencyOther> saveEfficiencyOther(
    EfficiencyOther efficiencyOther,
  ) async {
    final id = efficiencyOther.id;
    final response = await _authorizedRequest(
      id == null ? 'POST' : 'PUT',
      apiUri(id == null ? '/efficiency-other' : '/efficiency-other/$id'),
      headers: _jsonHeaders,
      body: jsonEncode(efficiencyOther.toJson()),
    );
    return EfficiencyOther.fromJson(
      _decodeOrThrowEfficiency(response) as Map<String, dynamic>,
    );
  }

  Future<List<MonthlyCapacityConfiguration>>
  fetchMonthlyCapacityConfigurations() async {
    final response = await _authorizedRequest(
      'GET',
      apiUri('/factory-configurations'),
    );
    final body = _decodeOrThrowMonthlyCapacity(response);
    return (body as List)
        .map(
          (e) =>
              MonthlyCapacityConfiguration.fromJson(e as Map<String, dynamic>),
        )
        .toList();
  }

  Future<void> createFactoryConfiguration(int factoryId, int year) async {
    final response = await _authorizedRequest(
      'POST',
      apiUri('/factories/$factoryId/configuration/$year'),
    );
    _decodeOrThrowMonthlyCapacity(response);
  }

  /// DELETE /factories/:factoryId/configuration/:year — soft-deletes the
  /// whole configuration (all 12 capacity + performance rows) for that
  /// factory and year; nothing is erased, so the pair can be added again.
  Future<void> deleteFactoryConfiguration(int factoryId, int year) async {
    final response = await _authorizedRequest(
      'DELETE',
      apiUri('/factories/$factoryId/configuration/$year'),
    );
    if (response.statusCode != 204 && response.statusCode != 200) {
      _decodeOrThrowMonthlyCapacity(response);
    }
  }

  Future<List<MonthlyCapacityMonth>> fetchMonthlyCapacity(
    int factoryId,
    int year,
  ) async {
    final response = await _authorizedRequest(
      'GET',
      apiUri('/factories/$factoryId/capacity/$year'),
    );
    final body = _decodeOrThrowMonthlyCapacity(response);
    return (body as List)
        .map((e) => MonthlyCapacityMonth.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<List<MonthlyCapacityMonth>> putMonthlyCapacity(
    int factoryId,
    int year,
    MonthlyCapacityUpsertRequest request,
  ) async {
    final response = await _authorizedRequest(
      'PUT',
      apiUri('/factories/$factoryId/capacity/$year'),
      headers: _jsonHeaders,
      body: jsonEncode(request.toJson()),
    );
    final body = _decodeOrThrowMonthlyCapacity(response);
    return (body as List)
        .map((e) => MonthlyCapacityMonth.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  /// GET /capacity-board. [year] is the fiscal year (April start, named by
  /// the calendar year it starts in); [quarters] (1-4, fiscal) or [months]
  /// (1-12, calendar; any month wins over the quarters) narrow the KPI
  /// cards, Performance Overview and breakdown period totals. Empty
  /// [factoryIds] = all factories combined; [buyerIds] count only those
  /// buyers' bookings (capacity is unaffected). Omitted params use the
  /// backend's defaults (the fiscal year containing today).
  Future<CapacityBoard> fetchCapacityBoard({
    int? year,
    Iterable<int> factoryIds = const [],
    Iterable<int> buyerIds = const [],
    Iterable<int> quarters = const [],
    Iterable<int> months = const [],
  }) async {
    String join(Iterable<int> v) => (v.toList()..sort()).join(',');
    final response = await _authorizedRequest(
      'GET',
      apiUri('/capacity-board', {
        if (year != null) 'year': '$year',
        if (factoryIds.isNotEmpty) 'factoryIds': join(factoryIds),
        if (buyerIds.isNotEmpty) 'buyerIds': join(buyerIds),
        if (quarters.isNotEmpty) 'quarters': join(quarters),
        if (months.isNotEmpty) 'months': join(months),
      }),
    );
    return CapacityBoard.fromJson(_decodeCapacityBoard(response));
  }

  /// GET /capacity-board/year — the fiscal year [year] (default: the one
  /// containing today) for every factory and period, so the Capacity Board
  /// filters by factory / quarter / month without further requests.
  Future<CapacityBoardYear> fetchCapacityBoardYear({int? year}) async {
    final response = await _authorizedRequest(
      'GET',
      apiUri('/capacity-board/year', {if (year != null) 'year': '$year'}),
    );
    return CapacityBoardYear.fromJson(_decodeCapacityBoard(response));
  }

  /// The JSON body of a Capacity Board response, or the backend's
  /// {"error": {"code", "message"}} as a [CapacityBoardApiException].
  Map<String, dynamic> _decodeCapacityBoard(http.Response response) {
    final status = response.statusCode;
    final decoded = response.body.isEmpty ? null : jsonDecode(response.body);
    if (status >= 200 && status < 300 && decoded is Map<String, dynamic>) {
      return decoded;
    }
    final error = decoded is Map<String, dynamic> ? decoded['error'] : null;
    final errorMap = error is Map<String, dynamic> ? error : const {};
    throw CapacityBoardApiException(
      status,
      errorMap['code'] as String? ?? 'request_failed',
      errorMap['message'] as String? ?? 'Request failed with status $status',
    );
  }

  Future<List<MonthlyPerformanceMonth>> fetchMonthlyPerformance(
    int factoryId,
    int year,
  ) async {
    final response = await _authorizedRequest(
      'GET',
      apiUri('/factories/$factoryId/performance/$year'),
    );
    final body = _decodeOrThrowMonthlyPerformance(response);
    return (body as List)
        .map((e) => MonthlyPerformanceMonth.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<List<MonthlyPerformanceMonth>> putMonthlyPerformance(
    int factoryId,
    int year,
    MonthlyPerformanceUpsertRequest request,
  ) async {
    final response = await _authorizedRequest(
      'PUT',
      apiUri('/factories/$factoryId/performance/$year'),
      headers: _jsonHeaders,
      body: jsonEncode(request.toJson()),
    );
    final body = _decodeOrThrowMonthlyPerformance(response);
    return (body as List)
        .map((e) => MonthlyPerformanceMonth.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<List<MonthlyOverviewMonth>> fetchMonthlyOverview(
    int factoryId,
    int year,
  ) async {
    final response = await _authorizedRequest(
      'GET',
      apiUri('/factories/$factoryId/overview/$year'),
    );
    final body = _decodeOrThrowMonthlyOverview(response);
    return (body as List)
        .map((e) => MonthlyOverviewMonth.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  /// GET /orderbook — the caller's own order-book rows (defaults to
  /// ?scope=mine server-side; see dbmodel.GenericService.ListMine). [all]
  /// asks for `scope=all` — every order in the groups where the caller holds
  /// cs_view_all (a 403 without it, so only pass it for a caller who does).
  Future<List<OrderBookSummary>> fetchOrderBookSummaries({
    int page = 1,
    int? pageSize,
    bool all = false,
  }) async {
    final response = await _authorizedRequest(
      'GET',
      apiUri('/orderbook', {
        'page': '$page',
        if (pageSize != null) 'pageSize': '$pageSize',
        if (all) 'scope': 'all',
      }),
    );
    final body = _decodeOrThrowOrderBook(response);
    // BaseController.List wraps rows in a {"items": [...], ...} page
    // envelope (see dbmodel.Page) rather than returning a bare array.
    final items = body is Map<String, dynamic>
        ? body['items'] as List?
        : body as List?;
    return (items ?? [])
        .map((e) => OrderBookSummary.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  /// GET /po-orderbook — PO rows attached to the caller's order-book rows.
  /// Pass [orderBookId] to get just that order's own POs, resolved
  /// server-side — always prefer this over fetching a page of every PO and
  /// filtering by orderBookId client-side, which silently drops that
  /// order's POs once there are more POs overall than fit on one page.
  ///
  /// [all] asks for `scope=all` (every user's POs, cs_view_all only).
  /// [approvalScope] asks for `scope=approval`, which permits an approver to
  /// see all POs on an order only while that order has a PO or edit request
  /// waiting at one of their approval stages.
  Future<List<PoOrderBookSummary>> fetchPoOrderBookSummaries({
    int page = 1,
    int? pageSize,
    int? orderBookId,
    bool all = false,
    bool approvalScope = false,
  }) async {
    final response = await _authorizedRequest(
      'GET',
      apiUri('/po-orderbook', {
        'page': '$page',
        if (pageSize != null) 'pageSize': '$pageSize',
        if (orderBookId != null) 'orderBookId': '$orderBookId',
        if (all) 'scope': 'all' else if (approvalScope) 'scope': 'approval',
      }),
    );
    final body = _decodeOrThrowPoOrderBook(response);
    final items = body is Map<String, dynamic>
        ? body['items'] as List?
        : body as List?;
    final summaries = (items ?? [])
        .map((e) => PoOrderBookSummary.fromJson(e as Map<String, dynamic>))
        .toList();
    // The generic list endpoint pages rows id-descending (see
    // backend2/internal/platform/dbmodel/repo.go), so the newest PO comes
    // back first. Every screen that numbers POs by position (#PO-01,
    // #PO-02 …) or lays out one card per PO would then renumber/reshuffle
    // them whenever a PO is added or edited. Sort oldest-first here — the
    // one place all those callers go through — so PO-01 stays PO-01 and a
    // newly added PO always lands last.
    summaries.sort((a, b) => a.id.compareTo(b.id));
    return summaries;
  }

  /// Loads every PO row for one order, even when it spans multiple pages.
  /// Use this when the caller needs a complete order-level matrix roll-up.
  Future<List<PoOrderBookSummary>> fetchAllPoOrderBookSummaries({
    required int orderBookId,
    int pageSize = 100,
  }) async {
    final size = pageSize.clamp(1, 100).toInt();
    final summaries = <PoOrderBookSummary>[];
    var page = 1;
    while (true) {
      final items = await fetchPoOrderBookSummaries(
        page: page,
        pageSize: size,
        orderBookId: orderBookId,
      );
      summaries.addAll(items);
      if (items.length < size) break;
      page++;
    }
    summaries.sort((a, b) => a.id.compareTo(b.id));
    return summaries;
  }

  /// GET /po-orderbook/summary — one row per Order Book id with that
  /// order's own POs rolled up (Order Qty, PO numbers, earliest PCD/ship
  /// date). Use this for a list of orders (the Order Book list page); it
  /// isn't paginated, so unlike [fetchPoOrderBookSummaries] every order is
  /// represented regardless of how many POs exist overall. [all] asks for
  /// `scope=all` (cs_view_all only), as on [fetchOrderBookSummaries].
  Future<List<PoOrderBookOrderSummary>> fetchPoOrderBookOrderSummaries({
    bool all = false,
  }) async {
    final response = await _authorizedRequest(
      'GET',
      apiUri('/po-orderbook/summary', all ? {'scope': 'all'} : null),
    );
    final body = _decodeOrThrowPoOrderBook(response);
    return (body as List)
        .map((e) => PoOrderBookOrderSummary.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  /// GET /orderbook/pending-breakdown — the Merchandising Dashboard's "Order
  /// Breakdown" tasks: orders booked with "Add size later" still waiting on
  /// their size breakdown, oldest first. Not paginated.
  Future<List<OrderBookPendingBreakdown>>
  fetchOrderBookPendingBreakdown() async {
    final response = await _authorizedRequest(
      'GET',
      apiUri('/orderbook/pending-breakdown'),
    );
    final body = _decodeOrThrowOrderBook(response);
    return (body as List)
        .map(
          (e) => OrderBookPendingBreakdown.fromJson(e as Map<String, dynamic>),
        )
        .toList();
  }

  /// GET /order-projections — the caller's order-projection rows. [all]
  /// asks for `scope=all` (cs_view_all only), as on [fetchOrderBookSummaries].
  Future<List<OrderProjectionSummary>> fetchOrderProjectionSummaries({
    int page = 1,
    int? pageSize,
    bool all = false,
  }) async {
    final response = await _authorizedRequest(
      'GET',
      apiUri('/order-projections', {
        'page': '$page',
        if (pageSize != null) 'pageSize': '$pageSize',
        if (all) 'scope': 'all',
      }),
    );
    final body = _decodeOrThrowOrderProjection(response);
    final items = body is Map<String, dynamic>
        ? body['items'] as List?
        : body as List?;
    return (items ?? [])
        .map((e) => OrderProjectionSummary.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  /// Fetches every order-projection row the caller can see, paging through
  /// GET /order-projections at the server's max page size until exhausted.
  /// Use this (not [fetchOrderProjectionSummaries]) wherever the whole list
  /// is wanted at once — e.g. the Order Projection page, which filters and
  /// searches entirely client-side over the full set. A single page is
  /// capped at 100 rows server-side (dbmodel.MaxPageSize); fetching just
  /// one page and treating it as "everything" silently drops whichever
  /// rows (often a whole factory's worth, since rows sort newest-first)
  /// don't fit once there's more than one page of data.
  Future<List<OrderProjectionSummary>> fetchAllOrderProjectionSummaries({
    bool all = false,
  }) async {
    const pageSize = 100; // backend2's dbmodel.MaxPageSize
    final out = <OrderProjectionSummary>[];
    var page = 1;
    while (true) {
      final rows = await fetchOrderProjectionSummaries(
        page: page,
        pageSize: pageSize,
        all: all,
      );
      out.addAll(rows);
      if (rows.length < pageSize) break;
      page++;
    }
    return out;
  }

  /// POST /order-projections — creates one order-projection row.
  Future<OrderProjection> createOrderProjection(
    OrderProjection projection,
  ) async {
    final response = await _authorizedRequest(
      'POST',
      apiUri('/order-projections'),
      headers: _jsonHeaders,
      body: jsonEncode(projection.toJson()),
    );
    return OrderProjection.fromJson(
      _decodeOrThrowOrderProjection(response) as Map<String, dynamic>,
    );
  }

  /// PATCH /order-projections/:id — updates only the supplied fields.
  Future<OrderProjection> patchOrderProjection(
    int id,
    Map<String, dynamic> changes, {
    int? version,
  }) async {
    final response = await _authorizedRequest(
      'PATCH',
      apiUri('/order-projections/$id'),
      headers: _jsonHeaders,
      body: jsonEncode(changes),
      version: version,
    );
    return OrderProjection.fromJson(
      _decodeOrThrowOrderProjection(response) as Map<String, dynamic>,
    );
  }

  /// GET /orderbook/:id.
  Future<OrderBook> fetchOrderBook(int id) async {
    final response = await _authorizedRequest('GET', apiUri('/orderbook/$id'));
    return OrderBook.fromJson(
      _decodeOrThrowOrderBook(response) as Map<String, dynamic>,
    );
  }

  /// POST /orderbook — creates one order-book row. [order.buyerName] is
  /// ignored by the server — it's always re-derived from [order.buyerId]
  /// against the buyers table (see OrderBook.BeforeCreate in
  /// backend2/models/orderbook.go). Returns the created row as saved (with
  /// its assigned id).
  Future<OrderBook> createOrderBook(OrderBook order) async {
    final response = await _authorizedRequest(
      'POST',
      apiUri('/orderbook'),
      headers: _jsonHeaders,
      body: jsonEncode(order.toJson()),
    );
    return OrderBook.fromJson(
      _decodeOrThrowOrderBook(response) as Map<String, dynamic>,
    );
  }

  /// PATCH /orderbook/:id — partial update; only the fields present in
  /// [changes] are touched.
  ///
  /// [version] is the order's version as loaded; see [_authorizedRequest].
  Future<OrderBook> patchOrderBook(
    int id,
    Map<String, dynamic> changes, {
    int? version,
  }) async {
    final response = await _authorizedRequest(
      'PATCH',
      apiUri('/orderbook/$id'),
      headers: _jsonHeaders,
      body: jsonEncode(changes),
      version: version,
    );
    return OrderBook.fromJson(
      _decodeOrThrowOrderBook(response) as Map<String, dynamic>,
    );
  }

  /// DELETE /orderbook/:id — soft-deletes the row.
  Future<void> deleteOrderBook(int id, {int? version}) async {
    final response = await _authorizedRequest(
      'DELETE',
      apiUri('/orderbook/$id'),
      version: version,
    );
    if (response.statusCode != 204 && response.statusCode != 200) {
      _decodeOrThrowOrderBook(response);
    }
  }

  /// POST /po-orderbook — creates one PO row attached to an order-book row
  /// (backend2/controllers/registry.go's generic PoOrderBook controller).
  /// [po.buyerName] is ignored by the server — it's always re-derived from
  /// [po.buyerId] against the buyers table (see PoOrderBook.BeforeCreate in
  /// backend2/models/po_orderbook.go). Returns the created row as saved
  /// (with its assigned id).
  Future<PoOrderBook> createPoOrderBook(PoOrderBook po) async {
    final response = await _authorizedRequest(
      'POST',
      apiUri('/po-orderbook'),
      headers: _jsonHeaders,
      body: jsonEncode(po.toJson()),
    );
    return PoOrderBook.fromJson(
      _decodeOrThrowPoOrderBook(response) as Map<String, dynamic>,
    );
  }

  /// PATCH /po-orderbook/:id — partial update; only the fields present in
  /// [changes] are touched.
  Future<PoOrderBook> patchPoOrderBook(
    int id,
    Map<String, dynamic> changes, {
    int? version,
  }) async {
    final response = await _authorizedRequest(
      'PATCH',
      apiUri('/po-orderbook/$id'),
      headers: _jsonHeaders,
      body: jsonEncode(changes),
      version: version,
    );
    return PoOrderBook.fromJson(
      _decodeOrThrowPoOrderBook(response) as Map<String, dynamic>,
    );
  }

  /// DELETE /po-orderbook/:id — soft-deletes the row.
  Future<void> deletePoOrderBook(int id, {int? version}) async {
    final response = await _authorizedRequest(
      'DELETE',
      apiUri('/po-orderbook/$id'),
      version: version,
    );
    if (response.statusCode != 204 && response.statusCode != 200) {
      _decodeOrThrowPoOrderBook(response);
    }
  }

  // -------------------------------------------------------------------------
  // PO approval flow (backend2 controllers/po_workflow_controller.go)
  // -------------------------------------------------------------------------

  /// Saves one PO from an order form by its status: a new PO is created (as
  /// a Draft); a Draft/Rejected one is patched in full; an Approved / Edit
  /// Requested one only in what it may still change directly (ship date,
  /// PCD, destination, attachments — qty, PO FOB and PO number go through an
  /// edit request); a PO awaiting Audit, superseded or cancelled is left
  /// alone. Returns the saved PO, or null when nothing was sent.
  Future<PoOrderBook?> savePoOrderBookFromForm(PoOrderBook po) async {
    if (po.isNew) return createPoOrderBook(po);
    final status = po.workflow.status;
    if (PoStatus.isLocked(status)) return null;
    if (PoStatus.isLogisticsOnly(status)) {
      return patchPoOrderBook(po.id, po.toLogisticsPatchJson());
    }
    return patchPoOrderBook(po.id, po.toPatchJson());
  }

  Future<PoOrderBook> _poStep(
    String path, {
    Map<String, dynamic>? body,
    int? version,
  }) async {
    final response = await _authorizedRequest(
      'POST',
      apiUri(path),
      headers: _jsonHeaders,
      body: body == null ? null : jsonEncode(body),
      version: version,
    );
    return PoOrderBook.fromJson(
      _decodeOrThrowPoOrderBook(response) as Map<String, dynamic>,
    );
  }

  /// POST /po-orderbook/check-duplicates — which of [poNumbers] [buyerId]
  /// already holds on a live PO (any merchant's), ignoring [excludeIds]
  /// (the POs being edited). Keyed by PO number.
  Future<Map<String, DuplicatePoInfo>> checkPoDuplicates({
    required int buyerId,
    required Iterable<String> poNumbers,
    Iterable<int> excludeIds = const [],
  }) async {
    final numbers = [
      for (final n in poNumbers)
        if (n.trim().isNotEmpty) n.trim(),
    ];
    if (buyerId <= 0 || numbers.isEmpty) return const {};
    final response = await _authorizedRequest(
      'POST',
      apiUri('/po-orderbook/check-duplicates'),
      headers: _jsonHeaders,
      body: jsonEncode({
        'buyerId': buyerId,
        'poNumbers': numbers,
        'excludeIds': excludeIds.where((id) => id > 0).toList(),
      }),
    );
    final body = _decodeOrThrowPoOrderBook(response) as Map<String, dynamic>;
    return {
      for (final d in body['duplicates'] as List? ?? const [])
        if (d is Map<String, dynamic> && d['existing'] is Map<String, dynamic>)
          '${d['poNumber'] ?? ''}': DuplicatePoInfo.fromJson(
            d['existing'] as Map<String, dynamic>,
          ),
    };
  }

  /// POST /po-orderbook/:id/submit — Draft/Rejected → Pending Approval.
  /// Refused (409 `cost_sheet_not_approved`) until the order's cost sheet is
  /// approved.
  Future<PoOrderBook> submitPo(int id, {int? version}) =>
      _poStep('/po-orderbook/$id/submit', version: version);

  /// POST /orderbook/:id/submit-pos — submits every Draft/Rejected PO of the
  /// order. Returns the submitted POs and, per failed PO, why.
  Future<
    ({
      List<PoOrderBook> submitted,
      List<({String poNumber, String code, String message})> failed,
    })
  >
  submitOrderPos(int orderBookId) async {
    final response = await _authorizedRequest(
      'POST',
      apiUri('/orderbook/$orderBookId/submit-pos'),
    );
    final body = _decodeOrThrowPoOrderBook(response) as Map<String, dynamic>;
    return (
      submitted: [
        for (final e in body['submitted'] as List? ?? const [])
          if (e is Map<String, dynamic>) PoOrderBook.fromJson(e),
      ],
      failed: [
        for (final e in body['failed'] as List? ?? const [])
          if (e is Map)
            (
              poNumber: '${e['poNumber'] ?? ''}',
              code: '${e['code'] ?? ''}',
              message: '${e['message'] ?? ''}',
            ),
      ],
    );
  }

  /// POST /po-orderbook/:id/approve — Audit approves a pending PO.
  Future<PoOrderBook> approvePo(int id, {String comment = ''}) =>
      _poStep('/po-orderbook/$id/approve', body: {'comment': comment});

  /// POST /po-orderbook/:id/reject — Audit rejects a pending PO; [reason]
  /// is required.
  Future<PoOrderBook> rejectPo(int id, String reason) =>
      _poStep('/po-orderbook/$id/reject', body: {'comment': reason});

  /// POST /po-orderbook/:id/cancel — the merchant cancels a Draft PO.
  Future<PoOrderBook> cancelPo(int id, {String reason = ''}) =>
      _poStep('/po-orderbook/$id/cancel', body: {'comment': reason});

  /// POST /po-orderbook/:id/change-requests — an edit request on an
  /// Approved PO: any of a new [poNumber], qty breakdown ([matrix]) and
  /// [poFob], or [cancel] with a [reason].
  Future<PoChangeRequest> createPoChangeRequest(
    int poId, {
    String? poNumber,
    double? poFob,
    List<PoOrderBookMatrixEntry>? matrix,
    bool cancel = false,
    String reason = '',
  }) async {
    final response = await _authorizedRequest(
      'POST',
      apiUri('/po-orderbook/$poId/change-requests'),
      headers: _jsonHeaders,
      body: jsonEncode({
        'poNumber': ?poNumber,
        'poFob': ?poFob,
        if (matrix != null) 'matrix': matrix.map((e) => e.toJson()).toList(),
        if (cancel) 'cancel': true,
        'reason': reason,
      }),
    );
    return PoChangeRequest.fromJson(
      _decodeOrThrowPoOrderBook(response) as Map<String, dynamic>,
    );
  }

  /// GET /po-orderbook/:id/change-requests — the PO's edit requests (with
  /// those of any PO it replaced or was replaced by), newest first.
  Future<List<PoChangeRequest>> fetchPoChangeRequests(int poId) async {
    final response = await _authorizedRequest(
      'GET',
      apiUri('/po-orderbook/$poId/change-requests'),
    );
    final body = _decodeOrThrowPoOrderBook(response) as List? ?? const [];
    return [
      for (final e in body)
        if (e is Map<String, dynamic>) PoChangeRequest.fromJson(e),
    ];
  }

  Future<PoChangeRequest> _decideChangeRequest(
    int id,
    String verb,
    String comment,
  ) async {
    final response = await _authorizedRequest(
      'POST',
      apiUri('/po-change-requests/$id/$verb'),
      headers: _jsonHeaders,
      body: jsonEncode({'comment': comment}),
    );
    return PoChangeRequest.fromJson(
      _decodeOrThrowPoOrderBook(response) as Map<String, dynamic>,
    );
  }

  /// POST /po-change-requests/:id/approve (Audit).
  Future<PoChangeRequest> approvePoChangeRequest(
    int id, {
    String comment = '',
  }) => _decideChangeRequest(id, 'approve', comment);

  /// POST /po-change-requests/:id/reject (Audit); [reason] is required.
  Future<PoChangeRequest> rejectPoChangeRequest(int id, String reason) =>
      _decideChangeRequest(id, 'reject', reason);

  /// GET /po-orderbook/approvals — Audit's queue of pending POs and edit
  /// requests.
  Future<PoApprovalQueue> fetchPoApprovals() async {
    final response = await _authorizedRequest(
      'GET',
      apiUri('/po-orderbook/approvals'),
    );
    return PoApprovalQueue.fromJson(
      _decodeOrThrowPoOrderBook(response) as Map<String, dynamic>,
    );
  }

  /// GET /activities/poorderbook/:id — the PO's timeline, newest first:
  /// who created / modified / submitted / approved it and when, with the
  /// field-level changes of each save.
  Future<List<PoActivityEntry>> fetchPoActivities(
    int poId, {
    int pageSize = 100,
  }) async {
    final response = await _authorizedRequest(
      'GET',
      apiUri('/activities/poorderbook/$poId', {'pageSize': '$pageSize'}),
    );
    final body = _decodeOrThrowPoOrderBook(response) as Map<String, dynamic>;
    return [
      for (final e in body['items'] as List? ?? const [])
        if (e is Map<String, dynamic>) PoActivityEntry.fromJson(e),
    ];
  }

  /// GET /files/view — one of our hosted files' bytes, streamed through the
  /// server (Firebase download URLs can't be fetched cross-origin), for the
  /// in-app attachment viewer. Order Book attachments are view-only: the
  /// viewer renders these bytes and offers no download.
  Future<({List<int> bytes, String contentType})> fetchFileForViewing(
    String url,
  ) async {
    final response = await _authorizedRequest(
      'GET',
      apiUri('/files/view', {'url': url}),
    );
    if (response.statusCode != 200) {
      _decodeOrThrowPoOrderBook(response);
      throw PoOrderBookApiException(
        response.statusCode,
        'Could not open the file',
      );
    }
    return (
      bytes: response.bodyBytes.toList(),
      contentType: response.headers['content-type'] ?? '',
    );
  }

  /// GET /cost-sheets/list — the Cost sheet list page's rows, newest first.
  ///
  /// The server lists only the caller's own sheets unless [all] asks for
  /// `scope=all` — every sheet in the groups where they hold cs_view_all,
  /// which an approver needs to see sheets merchants submitted. Without
  /// cs_view_all, `scope=all` is a 403, so only pass it for a caller who
  /// holds it.
  Future<List<CostSheetListItem>> fetchCostSheetList({
    bool all = false,
    String? status,
  }) async {
    final params = <String, String>{
      if (all) 'scope': 'all',
      if (status != null && status.isNotEmpty) 'status': status,
    };
    final response = await _authorizedRequest(
      'GET',
      apiUri('/cost-sheets/list', params.isEmpty ? null : params),
    );
    final body = _decodeOrThrowCostSheet(response) as List? ?? const [];
    return body
        .map((e) => CostSheetListItem.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  /// GET /cost-sheets/order-numbers — each order-book row's OAN, which is
  /// also its cost sheet number (`G<yy>-<order book id>`), plus the id of
  /// its cost sheet once one has been saved.
  ///
  /// Pass [orderBookId] for a single order (the Order Book Details page's
  /// OAN No header). Not paginated, so every order the caller can see is
  /// represented — safe to use for a whole list of orders.
  Future<List<CostSheetOrderNumber>> fetchCostSheetOrderNumbers({
    int? orderBookId,
    bool all = false,
  }) async {
    final response = await _authorizedRequest(
      'GET',
      apiUri('/cost-sheets/order-numbers', {
        if (orderBookId != null) 'orderBookId': '$orderBookId',
        if (all) 'scope': 'all',
      }),
    );
    final body = _decodeOrThrowCostSheet(response) as List? ?? const [];
    return body
        .map((e) => CostSheetOrderNumber.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  /// GET /cost-sheets/order-book/:id — [orderBookId]'s order, POs and cost
  /// sheet (null until the first save).
  Future<OrderCostSheet> fetchOrderCostSheet(int orderBookId) async {
    final response = await _authorizedRequest(
      'GET',
      apiUri('/cost-sheets/order-book/$orderBookId'),
    );
    return OrderCostSheet.fromJson(
      _decodeOrThrowCostSheet(response) as Map<String, dynamic>,
    );
  }

  /// GET /cost-sheets/:id/activities — the sheet's recorded writes, newest
  /// first (the most recent [pageSize], at most 100). Each carries its
  /// field-level changes, which the item popup's History pane filters down to
  /// one line.
  Future<List<CostSheetActivity>> fetchCostSheetActivities(
    int costSheetId, {
    int page = 1,
    int pageSize = 100,
  }) async {
    final response = await _authorizedRequest(
      'GET',
      apiUri('/cost-sheets/$costSheetId/activities', {
        'page': '$page',
        'pageSize': '$pageSize',
      }),
    );
    final body = _decodeOrThrowCostSheet(response) as Map<String, dynamic>;
    return [
      for (final item in (body['items'] as List? ?? const []))
        if (item is Map<String, dynamic>) CostSheetActivity.fromJson(item),
    ];
  }

  /// The sheet's whole activity feed, newest first: [fetchCostSheetActivities]
  /// read page by page (the server caps a page at 100) until it runs out, so
  /// a row's History is complete on a long-lived sheet. [maxPages] only
  /// guards against a runaway loop.
  Future<List<CostSheetActivity>> fetchAllCostSheetActivities(
    int costSheetId, {
    int maxPages = 50,
  }) async {
    const pageSize = 100;
    final all = <CostSheetActivity>[];
    for (var page = 1; page <= maxPages; page++) {
      final batch = await fetchCostSheetActivities(
        costSheetId,
        page: page,
        pageSize: pageSize,
      );
      all.addAll(batch);
      if (batch.length < pageSize) break;
    }
    return all;
  }

  /// GET /items/:id/approved-awards — each supplier approved for one USN.
  Future<List<ApprovedAward>> fetchItemApprovedAwards(int itemId) async {
    final response = await _authorizedRequest(
      'GET',
      apiUri('/items/$itemId/approved-awards'),
    );
    final body = _decodeOrThrowCostSheet(response) as Map<String, dynamic>;
    return [
      for (final r in (body['items'] as List? ?? const []))
        if (r is Map<String, dynamic>) ApprovedAward.fromJson(r),
    ];
  }

  /// PUT /cost-sheets/order-book/:id — saves the whole cost sheet (creating
  /// it on the first save): [status] is [costSheetDraftStatus] or
  /// [costSheetSubmittedStatus]; rows with an id are updated, rows without
  /// one created, and stored rows left out are deleted.
  Future<OrderCostSheet> saveOrderCostSheet(
    int orderBookId, {
    required String status,
    String? resubmitNote,
    required String season,
    required String payTeam,
    required String label,
    required int pack,
    required Map<String, dynamic> summary,
    required List<Map<String, dynamic>> itemSets,
    required List<Map<String, dynamic>> items,
    int? version,
  }) async {
    final response = await _authorizedRequest(
      'PUT',
      apiUri('/cost-sheets/order-book/$orderBookId'),
      headers: _jsonHeaders,
      body: jsonEncode({
        // The sheet's version as loaded: this save replaces every row, so a
        // sheet changed since is rejected (VersionConflictException).
        'version': ?version,
        'status': status,
        'season': season,
        'payTeam': payTeam,
        'label': label,
        'pack': pack,
        'summary': summary,
        'itemSets': itemSets,
        'items': items,
        'resubmitNote': resubmitNote,
      }),
    );
    return OrderCostSheet.fromJson(
      _decodeOrThrowCostSheet(response) as Map<String, dynamic>,
    );
  }

  /// POST /upload/orderbook-style-image — uploads one style image
  /// (backend2/fileuploader/orderbook_style_image.go converts it to WebP
  /// and generates a WebP thumbnail server-side) and returns the pair of
  /// hosted URLs. Call this up to twice (the form's slot caps at 2 images)
  /// and collect the results into OrderBook.styleImages/
  /// styleImageThumbnails before creating/patching the row — the server
  /// itself also rejects more than 2 either way.
  Future<OrderBookStyleImageUpload> uploadOrderBookStyleImage(
    List<int> fileBytes,
    String fileName,
  ) async {
    final token = await AuthStorage.accessToken;
    final request =
        http.MultipartRequest('POST', apiUri('/upload/orderbook-style-image'))
          ..headers.addAll({
            if (token != null) 'Authorization': 'Bearer $token',
          })
          ..files.add(
            http.MultipartFile.fromBytes(
              'myFile',
              fileBytes,
              filename: fileName,
            ),
          );

    final streamed = await _client.send(request);
    final response = await http.Response.fromStream(streamed);
    final body = _decodeOrThrowOrderBook(response) as Map<String, dynamic>;
    return OrderBookStyleImageUpload(
      url: body['url'] as String? ?? '',
      thumbnailUrl: body['thumbnailUrl'] as String? ?? '',
    );
  }

  /// POST /upload/item-image — uploads [fileBytes] (named [fileName]) to
  /// backend2/fileuploader/item_image.go, which converts it to WebP
  /// server-side, and returns the hosted URL. That URL is what gets saved
  /// onto a cost sheet line's Item.itemImage (the Add/Edit Fabric popup's
  /// "Upload Art Work" column).
  Future<String> uploadItemImage(List<int> fileBytes, String fileName) async {
    final token = await AuthStorage.accessToken;
    final request = http.MultipartRequest('POST', apiUri('/upload/item-image'))
      ..headers.addAll({if (token != null) 'Authorization': 'Bearer $token'})
      ..files.add(
        http.MultipartFile.fromBytes('myFile', fileBytes, filename: fileName),
      );

    final streamed = await _client.send(request);
    final response = await http.Response.fromStream(streamed);
    final body = _decodeOrThrow(response) as Map<String, dynamic>;
    return body['url'] as String? ?? '';
  }

  /// Auto Extract — sends a PO sheet (PDF, image, or CSV text converted
  /// from Excel) to backend2/controllers/po_extract_job_controller.go,
  /// which reads it with Gemini. [sizes] and [destinations] are the options
  /// the form offers, so the extracted values come back mapped onto them.
  /// [buyerName]/[buyerBrands] are the selected buyer, checked against the
  /// file (see PoAutoExtractResult.buyerMatchStatus). Throws
  /// [OrderBookApiException] (503 while the server has no GEMINI_API_KEY).
  ///
  /// Gemini can take minutes on a large sheet — longer than the server's
  /// reverse proxy keeps one request open — so this starts a job (POST
  /// /orderbook/auto-extract/jobs, answered at once with a job id) and then
  /// polls GET /orderbook/auto-extract/jobs/:id with short requests until
  /// the result is ready.
  Future<PoAutoExtractResult> autoExtractPoSheet(
    List<int> fileBytes,
    String fileName, {
    List<String> sizes = const [],
    List<String> destinations = const [],
    String? buyerName,
    List<String> buyerBrands = const [],
    int? buyerId,
    List<int> excludePoIds = const [],
  }) async {
    final token = await AuthStorage.accessToken;
    final request =
        http.MultipartRequest('POST', apiUri('/orderbook/auto-extract/jobs'))
          ..headers.addAll({
            if (token != null) 'Authorization': 'Bearer $token',
          })
          ..fields['sizes'] = jsonEncode(sizes)
          ..fields['destinations'] = jsonEncode(destinations)
          ..fields['buyerBrands'] = jsonEncode(buyerBrands)
          ..files.add(
            http.MultipartFile.fromBytes(
              'myFile',
              fileBytes,
              filename: fileName,
            ),
          );
    if (buyerName != null && buyerName.isNotEmpty) {
      request.fields['buyerName'] = buyerName;
    }
    // With the buyer's id the server also runs the duplicate-PO check on
    // every extracted PO number (PoAutoExtractResult.duplicates).
    if (buyerId != null && buyerId > 0) {
      request.fields['buyerId'] = '$buyerId';
      request.fields['excludeIds'] = jsonEncode(excludePoIds);
    }

    final streamed = await _client.send(request);
    final response = await http.Response.fromStream(streamed);
    final started = _decodeOrThrowOrderBook(response);
    final jobId = started is Map<String, dynamic> ? started['jobId'] : null;
    if (jobId is! String || jobId.isEmpty) {
      throw OrderBookApiException(
        response.statusCode,
        'Auto Extract could not start — please try again',
      );
    }
    return _pollAutoExtractJob(jobId);
  }

  /// Polls an Auto Extract job until it finishes. The server gives one
  /// extraction up to 5 minutes; this waits a little longer than that. A
  /// poll that fails on the way (network blip, proxy hiccup) is retried —
  /// only several failures in a row give up.
  Future<PoAutoExtractResult> _pollAutoExtractJob(String jobId) async {
    const interval = Duration(seconds: 2);
    const maxWait = Duration(minutes: 6);
    const maxFailuresInARow = 5;
    final deadline = DateTime.now().add(maxWait);
    final uri = apiUri('/orderbook/auto-extract/jobs/$jobId');
    var failuresInARow = 0;

    while (true) {
      await Future<void>.delayed(interval);
      if (DateTime.now().isAfter(deadline)) {
        throw OrderBookApiException(
          504,
          'Auto Extract is taking too long — please try again',
        );
      }

      final dynamic body;
      try {
        final token = await AuthStorage.accessToken;
        final response = await _client.get(
          uri,
          headers: {if (token != null) 'Authorization': 'Bearer $token'},
        );
        // 404: the job expired or the server restarted — polling again
        // won't bring it back.
        if (response.statusCode == 404) {
          throw OrderBookApiException(
            404,
            'Auto Extract was interrupted — please try again',
          );
        }
        body = _decodeOrThrowOrderBook(response);
      } on OrderBookApiException catch (e) {
        if (e.statusCode == 404 || e.statusCode == 401 || e.statusCode == 403) {
          rethrow;
        }
        if (++failuresInARow >= maxFailuresInARow) rethrow;
        continue;
      } catch (_) {
        if (++failuresInARow >= maxFailuresInARow) {
          throw OrderBookApiException(
            0,
            'Lost connection to the server during Auto Extract — please try again',
          );
        }
        continue;
      }
      failuresInARow = 0;

      if (body is! Map<String, dynamic>) continue;
      switch (body['status']) {
        case 'done':
          return PoAutoExtractResult.fromJson(
            body['result'] as Map<String, dynamic>,
          );
        case 'failed':
          final error = body['error'];
          final message = error is Map<String, dynamic>
              ? error['message'] as String?
              : null;
          throw OrderBookApiException(
            502,
            (message == null || message.isEmpty)
                ? 'could not read the PO sheet — please try again or fill the form manually'
                : message,
          );
        default:
          // Still running.
          continue;
      }
    }
  }

  /// POST /orderbook/import — uploads an Order Book Excel template (the
  /// layout [downloadOrderBookExcel] produces) to backend2/controllers/
  /// orderbook_import_controller.go, which books every row as an order +
  /// PO and skips rows already stored. Throws [OrderBookApiException] — a
  /// 400 when the file isn't that template.
  Future<OrderBookImportResult> importOrderBookExcel(
    List<int> fileBytes,
    String fileName,
  ) async {
    final token = await AuthStorage.accessToken;
    final request = http.MultipartRequest('POST', apiUri('/orderbook/import'))
      ..headers.addAll({if (token != null) 'Authorization': 'Bearer $token'})
      ..files.add(
        http.MultipartFile.fromBytes('file', fileBytes, filename: fileName),
      );

    final streamed = await _client.send(request);
    final response = await http.Response.fromStream(streamed);
    return OrderBookImportResult.fromJson(
      _decodeOrThrowOrderBook(response) as Map<String, dynamic>,
    );
  }

  /// GET /orderbook/export — the caller's orders as an .xlsx in the Order
  /// Book template layout (backend2/controllers/
  /// orderbook_export_controller.go), one row per PO, ready to edit and
  /// upload again through [importOrderBookExcel]. Throws
  /// [OrderBookApiException].
  Future<Uint8List> downloadOrderBookExcel() async {
    final response = await _authorizedRequest(
      'GET',
      apiUri('/orderbook/export'),
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      _decodeOrThrowOrderBook(response);
    }
    return response.bodyBytes;
  }

  /// POST /upload/firebase — uploads [fileBytes] (named [fileName]) to
  /// backend2's generic file uploader (backend2/fileuploader/fileuploader.go)
  /// and returns the hosted download URL. Used by Document Management's
  /// upload slots: the returned URL is what gets saved onto one of
  /// Buyer.Documents' six URL fields before the buyer itself is submitted.
  ///
  /// A signed-in supplier can't use the staff route, so the supplier portal
  /// passes [path] = '/supplier-portal/upload' (same uploader behind it).
  Future<String> uploadFile(
    List<int> fileBytes,
    String fileName, {
    String path = '/upload/firebase',
  }) async {
    final token = await AuthStorage.accessToken;
    final request = http.MultipartRequest('POST', apiUri(path))
      ..headers.addAll({if (token != null) 'Authorization': 'Bearer $token'})
      ..files.add(
        http.MultipartFile.fromBytes('myFile', fileBytes, filename: fileName),
      );

    final streamed = await _client.send(request);
    final response = await http.Response.fromStream(streamed);
    final body = _decodeOrThrow(response) as Map<String, dynamic>;
    return body['url'] as String? ?? '';
  }

  Future<Uint8List> downloadHostedFile(String url) async {
    final response = await _authorizedRequest(
      'GET',
      apiUri('/files/download', {'url': url}),
    );
    if (response.statusCode < 200 ||
        response.statusCode >= 300 ||
        response.bodyBytes.isEmpty) {
      throw Exception('File download failed (${response.statusCode})');
    }
    return response.bodyBytes;
  }

  /// Sends [method]/[uri] with the current access token attached (see
  /// AuthStorage.accessToken), retrying exactly once — after a token
  /// refresh — if the first attempt comes back 401. This is what requirement
  /// #3's route protection actually needs client-side: backend2's protected
  /// routes (authz.AuthMiddleware) now reject every request with no/expired
  /// token, and a short-lived access token expiring mid-session shouldn't
  /// force a full re-login. A second 401 (refresh itself failed, or the new
  /// token was also rejected) is returned as-is — _decodeOrThrow turns it
  /// into a BuyerApiException the caller can act on, and routes.dart's
  /// redirect guard sends the user back to /dev/login on the next
  /// navigation once AuthApi.refresh has cleared the stored session.
  ///
  /// [version] is the record version the caller loaded; it is sent as
  /// `If-Match` on writes so backend2 can tell a stale write from a current
  /// one (see backend2/internal/platform/dbmodel/concurrency.go). A stale
  /// write that touches a field someone else changed meanwhile comes back
  /// as 409 `version_conflict` and is thrown here as a
  /// [VersionConflictException], whichever resource it was for. A stale
  /// write that touches different fields is merged server-side and succeeds
  /// ([lastWriteMerged]). Null (or < 1) sends no version: last write wins.
  Future<http.Response> _authorizedRequest(
    String method,
    Uri uri, {
    Map<String, String>? headers,
    Object? body,
    int? version,
  }) async {
    Future<http.Response> attempt() async {
      final token = await AuthStorage.accessToken;
      final mergedHeaders = {
        ...?headers,
        if (token != null) 'Authorization': 'Bearer $token',
        if (version != null && version > 0) 'If-Match': '$version',
      };
      switch (method) {
        case 'GET':
          return _client.get(uri, headers: mergedHeaders);
        case 'POST':
          return _client.post(uri, headers: mergedHeaders, body: body);
        case 'PUT':
          return _client.put(uri, headers: mergedHeaders, body: body);
        case 'PATCH':
          return _client.patch(uri, headers: mergedHeaders, body: body);
        case 'DELETE':
          return _client.delete(uri, headers: mergedHeaders, body: body);
        default:
          throw ArgumentError('Unsupported method: $method');
      }
    }

    var response = await attempt();
    if (response.statusCode == 401 && await _authApi.refresh()) {
      response = await attempt();
    }

    if (method != 'GET') {
      lastWriteMerged = response.headers.containsKey('x-merged-from');
      lastRecordVersion = int.tryParse(
        response.headers['x-record-version'] ?? '',
      );
    }
    final conflict = VersionConflictException.tryParse(
      response.statusCode,
      response.body,
    );
    if (conflict != null) throw conflict;
    return response;
  }

  /// Decodes a 2xx response body as JSON, or throws [BuyerApiException]
  /// carrying whatever error/validation payload backend2 sent back.
  dynamic _decodeOrThrow(http.Response response) {
    final status = response.statusCode;
    final hasBody = response.body.isNotEmpty;
    dynamic decoded;
    try {
      decoded = hasBody ? jsonDecode(response.body) : null;
    } on FormatException {
      if (status >= 200 && status < 300) rethrow;
      throw BuyerApiException(status, 'Request failed with status $status');
    }

    if (status >= 200 && status < 300) {
      return decoded;
    }

    if (decoded is Map<String, dynamic>) {
      // backend2's respondValidationError sends {"errors": [{"field",
      // "tag", "message"}, ...]} on a 422; everything else sends
      // {"error": "..."}.
      final rawErrors = decoded['errors'] as List?;
      final fieldErrors = rawErrors
          ?.map((e) => BuyerFieldError.fromJson(e as Map<String, dynamic>))
          .toList();
      final message =
          errorMessageFromBody(decoded) ??
          (fieldErrors != null && fieldErrors.isNotEmpty
              ? fieldErrors.join(', ')
              : null) ??
          'Request failed';
      throw BuyerApiException(status, message, fieldErrors: fieldErrors);
    }

    throw BuyerApiException(status, 'Request failed with status $status');
  }

  /// Same decoding as [_decodeOrThrow], but for factory calls — throws
  /// [FactoryApiException] carrying [FactoryFieldError]s instead.
  dynamic _decodeOrThrowFactory(http.Response response) {
    final status = response.statusCode;
    final hasBody = response.body.isNotEmpty;
    final decoded = hasBody ? jsonDecode(response.body) : null;

    if (status >= 200 && status < 300) {
      return decoded;
    }

    if (decoded is Map<String, dynamic>) {
      final rawErrors = decoded['errors'] as List?;
      final fieldErrors = rawErrors
          ?.map((e) => FactoryFieldError.fromJson(e as Map<String, dynamic>))
          .toList();
      final message =
          errorMessageFromBody(decoded) ??
          (fieldErrors != null && fieldErrors.isNotEmpty
              ? fieldErrors.join(', ')
              : null) ??
          'Request failed';
      throw FactoryApiException(status, message, fieldErrors: fieldErrors);
    }

    throw FactoryApiException(status, 'Request failed with status $status');
  }

  /// Same decoding as [_decodeOrThrow], but for order-book calls — throws
  /// [OrderBookApiException] carrying [OrderBookFieldError]s instead.
  dynamic _decodeOrThrowOrderBook(http.Response response) {
    final status = response.statusCode;
    final hasBody = response.body.isNotEmpty;
    final dynamic decoded;
    try {
      decoded = hasBody ? jsonDecode(response.body) : null;
    } on FormatException {
      // Not JSON — typically a reverse proxy's HTML error page (502/504
      // when backend2 is down or too slow, 413 when the upload is too big).
      throw OrderBookApiException(status, _nonJsonErrorMessage(status));
    }

    if (status >= 200 && status < 300) {
      return decoded;
    }

    if (decoded is Map<String, dynamic>) {
      final rawErrors = decoded['errors'] as List?;
      final fieldErrors = rawErrors
          ?.map((e) => OrderBookFieldError.fromJson(e as Map<String, dynamic>))
          .toList();
      final message =
          errorMessageFromBody(decoded) ??
          (fieldErrors != null && fieldErrors.isNotEmpty
              ? fieldErrors.join(', ')
              : null) ??
          'Request failed';
      throw OrderBookApiException(status, message, fieldErrors: fieldErrors);
    }

    throw OrderBookApiException(status, 'Request failed with status $status');
  }

  /// Message for a response whose body isn't JSON, by status.
  String _nonJsonErrorMessage(int status) => switch (status) {
    413 => 'The file is too large for the server',
    502 || 503 => 'The server is not reachable right now — please try again',
    504 => 'The server took too long to respond — please try again',
    _ => 'Unexpected response from the server (status $status)',
  };

  /// Same decoding as [_decodeOrThrow], but for PO-order-book calls — throws
  /// [PoOrderBookApiException] carrying [PoOrderBookFieldError]s instead.
  dynamic _decodeOrThrowPoOrderBook(http.Response response) {
    final status = response.statusCode;
    final hasBody = response.body.isNotEmpty;
    final decoded = hasBody ? jsonDecode(response.body) : null;

    if (status >= 200 && status < 300) {
      return decoded;
    }

    if (decoded is Map<String, dynamic>) {
      final rawErrors = decoded['errors'] as List?;
      final fieldErrors = rawErrors
          ?.map(
            (e) => PoOrderBookFieldError.fromJson(e as Map<String, dynamic>),
          )
          .toList();
      final message =
          errorMessageFromBody(decoded) ??
          (fieldErrors != null && fieldErrors.isNotEmpty
              ? fieldErrors.join(', ')
              : null) ??
          'Request failed';
      final error = decoded['error'];
      final code = error is Map ? '${error['code'] ?? ''}' : '';
      final details = decoded['details'];
      throw PoOrderBookApiException(
        status,
        message,
        fieldErrors: fieldErrors,
        code: code,
        duplicate: code == 'duplicate_po' && details is Map<String, dynamic>
            ? DuplicatePoInfo.fromJson(details)
            : null,
      );
    }

    throw PoOrderBookApiException(status, 'Request failed with status $status');
  }

  dynamic _decodeOrThrowOrderProjection(http.Response response) {
    final status = response.statusCode;
    final hasBody = response.body.isNotEmpty;
    final decoded = hasBody ? jsonDecode(response.body) : null;

    if (status >= 200 && status < 300) return decoded;

    if (decoded is Map<String, dynamic>) {
      final rawErrors = decoded['errors'] as List?;
      final fieldErrors = rawErrors
          ?.map(
            (e) =>
                OrderProjectionFieldError.fromJson(e as Map<String, dynamic>),
          )
          .toList();
      final message =
          errorMessageFromBody(decoded) ??
          (fieldErrors != null && fieldErrors.isNotEmpty
              ? fieldErrors.join(', ')
              : null) ??
          'Request failed';
      throw OrderProjectionApiException(
        status,
        message,
        fieldErrors: fieldErrors,
      );
    }

    throw OrderProjectionApiException(
      status,
      'Request failed with status $status',
    );
  }

  dynamic _decodeOrThrowMonthlyCapacity(http.Response response) {
    final status = response.statusCode;
    final decoded = response.body.isEmpty ? null : jsonDecode(response.body);
    if (status >= 200 && status < 300) return decoded;
    final error = decoded is Map<String, dynamic> ? decoded['error'] : null;
    final errorMap = error is Map<String, dynamic> ? error : const {};
    throw MonthlyCapacityApiException(
      status,
      errorMap['code'] as String? ?? 'request_failed',
      errorMap['message'] as String? ?? 'Request failed',
    );
  }

  dynamic _decodeOrThrowMonthlyPerformance(http.Response response) {
    final status = response.statusCode;
    final decoded = response.body.isEmpty ? null : jsonDecode(response.body);
    if (status >= 200 && status < 300) return decoded;
    final error = decoded is Map<String, dynamic> ? decoded['error'] : null;
    final errorMap = error is Map<String, dynamic> ? error : const {};
    throw MonthlyPerformanceApiException(
      status,
      errorMap['code'] as String? ?? 'request_failed',
      errorMap['message'] as String? ?? 'Request failed',
    );
  }

  dynamic _decodeOrThrowMonthlyOverview(http.Response response) {
    final status = response.statusCode;
    final decoded = response.body.isEmpty ? null : jsonDecode(response.body);
    if (status >= 200 && status < 300) return decoded;
    final error = decoded is Map<String, dynamic> ? decoded['error'] : null;
    final errorMap = error is Map<String, dynamic> ? error : const {};
    throw MonthlyCapacityApiException(
      status,
      errorMap['code'] as String? ?? 'request_failed',
      errorMap['message'] as String? ?? 'Request failed',
    );
  }

  /// POST /cost-sheets/order-book/:id/rows — saves just-added rows, and
  /// creates the order's cost sheet if the first row is what converts the
  /// order into one. [status] is the draft status to store the sheet under
  /// ([costSheetCreatedStatus]); only a draft status is accepted here,
  /// since adding a row never submits a sheet.
  Future<OrderCostSheetRows> addOrderCostSheetRows(
    int orderBookId, {
    required String status,
    required String season,
    required String payTeam,
    required String label,
    required int pack,
    required Map<String, dynamic> summary,
    List<Map<String, dynamic>> itemSets = const [],
    List<Map<String, dynamic>> items = const [],
  }) async {
    final response = await _authorizedRequest(
      'POST',
      apiUri('/cost-sheets/order-book/$orderBookId/rows'),
      headers: _jsonHeaders,
      body: jsonEncode({
        'status': status,
        'season': season,
        'payTeam': payTeam,
        'label': label,
        'pack': pack,
        'summary': summary,
        'itemSets': itemSets,
        'items': items,
      }),
    );
    return OrderCostSheetRows.fromJson(
      _decodeOrThrowCostSheet(response) as Map<String, dynamic>,
    );
  }

  /// Moves one Revision Log row through its own little workflow —
  /// PATCH /cost-sheets/order-book/:id/revisions/:itemId. The merchant
  /// submits a revision to Audit, Audit accepts it or sends it back; see
  /// [CostSheetRevisionStatus]. Returns the row as stored.
  Future<CostSheetLine> updateCostSheetRevisionStatus(
    int orderBookId,
    int itemId, {
    required String status,
    String? comment,
    Map<String, dynamic>? summary,
  }) async {
    final response = await _authorizedRequest(
      'PATCH',
      apiUri('/cost-sheets/order-book/$orderBookId/revisions/$itemId'),
      headers: _jsonHeaders,
      body: jsonEncode({
        'revisionStatus': status,
        'comment': ?comment,
        'summary': ?summary,
      }),
    );
    return CostSheetLine.fromJson(
      _decodeOrThrowCostSheet(response) as Map<String, dynamic>,
    );
  }

  Future<void> deleteOrderCostSheetRows(
    int orderBookId, {
    List<int> itemSetIds = const [],
    List<int> itemIds = const [],
    Map<String, dynamic>? summary,
  }) async {
    final response = await _authorizedRequest(
      'DELETE',
      apiUri('/cost-sheets/order-book/$orderBookId/rows'),
      headers: _jsonHeaders,
      body: jsonEncode({
        'itemSetIds': itemSetIds,
        'itemIds': itemIds,
        'summary': ?summary,
      }),
    );
    _decodeOrThrowCostSheet(response);
  }

  // --- Revision Log: "Update Order Information" --------------------------
  //
  // The third tab's rows live in their own table with their own two-stage
  // flow (backend2 models.RevisionLogUpdateOrder) — the merchant creates
  // and submits, Audit checks, then the CEO. See [RevisionOrderStatus].

  /// GET /cost-sheets/order-book/:id/order-revisions — every order-level
  /// change raised on this order's sheet.
  Future<List<RevisionLogUpdateOrderLine>> fetchRevisionOrderChanges(
    int orderBookId,
  ) async {
    final response = await _authorizedRequest(
      'GET',
      apiUri('/cost-sheets/order-book/$orderBookId/order-revisions'),
      headers: _jsonHeaders,
    );
    final body = _decodeOrThrowCostSheet(response) as List? ?? const [];
    return [
      for (final row in body)
        RevisionLogUpdateOrderLine.fromJson(row as Map<String, dynamic>),
    ];
  }

  /// POST /cost-sheets/order-book/:id/order-revisions — raises a new
  /// change. The server creates it in draft
  /// ([RevisionOrderStatus.draft]), which is the only point it can still
  /// be deleted.
  Future<RevisionLogUpdateOrderLine> createRevisionOrderChange(
    int orderBookId,
    RevisionLogUpdateOrderLine row,
  ) async {
    final response = await _authorizedRequest(
      'POST',
      apiUri('/cost-sheets/order-book/$orderBookId/order-revisions'),
      headers: _jsonHeaders,
      body: jsonEncode(row.toJson()),
    );
    return RevisionLogUpdateOrderLine.fromJson(
      _decodeOrThrowCostSheet(response) as Map<String, dynamic>,
    );
  }

  /// PATCH /cost-sheets/order-book/:id/order-revisions/:rowId — the
  /// merchant correcting a row. Only accepted while the row is theirs: in
  /// draft, or sent back by an approver (see
  /// [RevisionLogUpdateOrderLine.isEditable]).
  Future<RevisionLogUpdateOrderLine> updateRevisionOrderChange(
    int orderBookId,
    RevisionLogUpdateOrderLine row,
  ) async {
    final response = await _authorizedRequest(
      'PATCH',
      apiUri('/cost-sheets/order-book/$orderBookId/order-revisions/${row.id}'),
      headers: _jsonHeaders,
      body: jsonEncode({...row.toJson(), 'version': row.version}),
    );
    return RevisionLogUpdateOrderLine.fromJson(
      _decodeOrThrowCostSheet(response) as Map<String, dynamic>,
    );
  }

  /// PATCH /cost-sheets/order-book/:id/order-revisions/:rowId/status —
  /// the whole flow in one call: the merchant submits (and resubmits),
  /// Audit passes the row on or sends it back, the CEO approves it or
  /// sends it back. [comment] is why, on a send-back. Returns the row as
  /// stored.
  Future<RevisionLogUpdateOrderLine> updateRevisionOrderChangeStatus(
    int orderBookId,
    int rowId, {
    required String status,
    String? comment,
    Map<String, dynamic>? summary,
  }) async {
    final response = await _authorizedRequest(
      'PATCH',
      apiUri(
        '/cost-sheets/order-book/$orderBookId/order-revisions/$rowId/status',
      ),
      headers: _jsonHeaders,
      body: jsonEncode({
        'status': status,
        'comment': ?comment,
        'summary': ?summary,
      }),
    );
    return RevisionLogUpdateOrderLine.fromJson(
      _decodeOrThrowCostSheet(response) as Map<String, dynamic>,
    );
  }

  /// DELETE /cost-sheets/order-book/:id/order-revisions/:rowId. The
  /// server refuses once the row has been submitted — check
  /// [RevisionLogUpdateOrderLine.isDeletable] before offering it.
  Future<void> deleteRevisionOrderChange(int orderBookId, int rowId) async {
    final response = await _authorizedRequest(
      'DELETE',
      apiUri('/cost-sheets/order-book/$orderBookId/order-revisions/$rowId'),
      headers: _jsonHeaders,
    );
    _decodeOrThrowCostSheet(response);
  }

  Future<OrderCostSheetRows> updateOrderCostSheetRows(
    int orderBookId, {
    List<Map<String, dynamic>> itemSets = const [],
    List<Map<String, dynamic>> items = const [],
    Map<String, dynamic>? summary,
  }) async {
    final response = await _authorizedRequest(
      'PUT',
      apiUri('/cost-sheets/order-book/$orderBookId/rows'),
      headers: _jsonHeaders,
      body: jsonEncode({
        'itemSets': itemSets,
        'items': items,
        'summary': ?summary,
      }),
    );
    return OrderCostSheetRows.fromJson(
      _decodeOrThrowCostSheet(response) as Map<String, dynamic>,
    );
  }

  /// PATCH /cost-sheets/:id — [version] is the sheet's version as loaded; a
  /// change to a field someone else edited meanwhile throws
  /// [VersionConflictException], other fields are merged (lastWriteMerged).
  /// Returns the sheet's new version, which the caller must hold on to.
  Future<int?> patchCostSheet(
    int id,
    Map<String, dynamic> changes, {
    int? version,
  }) async {
    final response = await _authorizedRequest(
      'PATCH',
      apiUri('/cost-sheets/$id'),
      headers: _jsonHeaders,
      body: jsonEncode(changes),
      version: version,
    );
    final body = _decodeOrThrowCostSheet(response);
    return body is Map<String, dynamic>
        ? (body['version'] as num?)?.toInt()
        : null;
  }

  // --- Activity log: timelines, comments and replies -------------------

  Future<CostSheetMessagePage> fetchCostSheetMessages(
    int costSheetId, {
    int limit = 30,
    String? cursor,
  }) async {
    final response = await _authorizedRequest(
      'GET',
      apiUri('/cost-sheets/$costSheetId/messages', {
        'limit': '$limit',
        if (cursor != null && cursor.isNotEmpty) 'cursor': cursor,
      }),
    );
    return CostSheetMessagePage.fromJson(
      _decodeOrThrowCostSheet(response) as Map<String, dynamic>,
    );
  }

  Future<CostSheetMessage> postCostSheetMessage(
    int costSheetId,
    String message,
  ) async {
    final response = await _authorizedRequest(
      'POST',
      apiUri('/cost-sheets/$costSheetId/messages'),
      headers: _jsonHeaders,
      body: jsonEncode({'message': message}),
    );
    return CostSheetMessage.fromJson(
      _decodeOrThrowCostSheet(response) as Map<String, dynamic>,
    );
  }

  /// Clears this chat thread from the Merchant Dashboard's unread counts.
  Future<void> markCostSheetMessagesRead(int costSheetId) async {
    final response = await _authorizedRequest(
      'POST',
      apiUri('/cost-sheets/$costSheetId/messages/read'),
    );
    _decodeOrThrowCostSheet(response);
  }

  /// GET /cost-sheets/:id/activities as a conversation — the cost sheet's
  /// timeline (its edits and the comments on it), newest first, each root
  /// with its replies. [fetchCostSheetActivities] is the same endpoint read
  /// as plain change records, for the History pane.
  Future<List<CommentEntry>> fetchCostSheetThread(
    int costSheetId, {
    int page = 1,
    int pageSize = 50,
  }) => _fetchActivityFeed('/cost-sheets/$costSheetId/activities', {
    'topLevel': 'true',
    'withReplies': 'true',
    'page': '$page',
    'pageSize': '$pageSize',
  });

  /// GET /items/:id/activities — one item line's timeline: its own rows
  /// and comments plus the cost sheet saves that changed it.
  Future<List<CommentEntry>> fetchItemActivities(
    int itemId, {
    int page = 1,
    int pageSize = 50,
  }) => _fetchActivityFeed('/items/$itemId/activities', {
    'topLevel': 'true',
    'withReplies': 'true',
    'page': '$page',
    'pageSize': '$pageSize',
  });

  /// GET /activities/:entityType/:entityId — one record's comment thread,
  /// each root with its replies. `biddinginvite` is a supplier's thread on
  /// a bidding event (the Active Bidding details page's Comments column),
  /// keyed by the invite id.
  Future<List<CommentEntry>> fetchRecordThread(
    String entityType,
    int entityId, {
    int page = 1,
    int pageSize = 50,
  }) => _fetchActivityFeed('/activities/$entityType/$entityId', {
    'topLevel': 'true',
    'withReplies': 'true',
    'page': '$page',
    'pageSize': '$pageSize',
  });

  /// POST /activities/:entityType/:entityId/read — marks the record's
  /// thread read up to now, clearing its unread count for this user.
  /// Entity types: `costsheet`, `item`, `biddinginvite`.
  Future<void> markActivityRead(String entityType, int entityId) async {
    final response = await _authorizedRequest(
      'POST',
      apiUri('/activities/$entityType/$entityId/read'),
    );
    _decodeOrThrowCostSheet(response);
  }

  /// GET /activities — the cross-record feed behind the dashboard's Recent
  /// Activity, newest first. Replies come back as rows of their own unless
  /// [topLevel]; [withReplies] embeds each root's thread.
  Future<List<CommentEntry>> fetchRecentActivities({
    int page = 1,
    int pageSize = 6,
    bool topLevel = false,
    bool withReplies = false,
  }) => _fetchActivityFeed('/activities', {
    if (topLevel) 'topLevel': 'true',
    if (withReplies) 'withReplies': 'true',
    'page': '$page',
    'pageSize': '$pageSize',
  });

  /// GET /users/activities — the Role List's conversation log: user
  /// accounts created and role changes, newest first. Needs user:manage.
  Future<List<CommentEntry>> fetchUserAccountActivities({int pageSize = 100}) =>
      _fetchActivityFeed('/users/activities', {'pageSize': '$pageSize'});

  /// GET /activities?id=`root`&withReplies=true — the whole thread [entry]
  /// belongs to (its root and every reply), whether [entry] is the root or
  /// one of the replies.
  Future<List<CommentEntry>> fetchActivityThread(CommentEntry entry) {
    final rootId = entry.threadId ?? entry.parentId ?? entry.id;
    return _fetchActivityFeed('/activities', {
      'id': '$rootId',
      'withReplies': 'true',
    });
  }

  /// POST /activities/:entityType/:entityId/comments — adds a comment to a
  /// cost sheet's (`costsheet`) or an item line's (`item`) timeline, or a
  /// reply when [parentId] is set. [title] is the subject the comment is
  /// written under, for the screens that ask for one — the USN Pool's
  /// Status popup sends the item field its query is about, and that is
  /// what heads the row wherever the comment is read.
  Future<CommentEntry> postActivityComment(
    String entityType,
    int entityId,
    String message, {
    int? parentId,
    String? title,
    String? attachmentUrl,
    String? attachmentName,
  }) async {
    final response = await _authorizedRequest(
      'POST',
      apiUri('/activities/$entityType/$entityId/comments'),
      headers: _jsonHeaders,
      body: jsonEncode({
        'message': message,
        'parentId': ?parentId,
        'title': ?title,
        'attachmentUrl': ?attachmentUrl,
        'attachmentName': ?attachmentName,
      }),
    );
    return CommentEntry.fromActivityJson(
      _decodeOrThrowCostSheet(response) as Map<String, dynamic>,
    );
  }

  Future<List<CommentEntry>> _fetchActivityFeed(
    String path,
    Map<String, String> query,
  ) async {
    final response = await _authorizedRequest('GET', apiUri(path, query));
    final body = _decodeOrThrowCostSheet(response);
    final items = body is Map<String, dynamic> ? body['items'] : null;
    return (items as List? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(CommentEntry.fromActivityJson)
        .toList();
  }

  dynamic _decodeOrThrowEfficiency(http.Response response) {
    final status = response.statusCode;
    final decoded = response.body.isNotEmpty ? jsonDecode(response.body) : null;

    if (status >= 200 && status < 300) return decoded;

    String? message;
    if (decoded is Map<String, dynamic>) {
      message = errorMessageFromBody(decoded);
      final errors = decoded['errors'];
      if (message == null && errors is List && errors.isNotEmpty) {
        message = errors
            .map(
              (e) => e is Map<String, dynamic>
                  ? (e['message'] as String? ?? e['field']?.toString() ?? '')
                  : e.toString(),
            )
            .join(', ');
      }
    }
    throw EfficiencyApiException(
      status,
      message ?? 'Request failed with status $status',
    );
  }

  dynamic _decodeOrThrowCostSheet(http.Response response) {
    final status = response.statusCode;
    final decoded = response.body.isNotEmpty ? jsonDecode(response.body) : null;

    if (status >= 200 && status < 300) {
      return decoded;
    }

    String? message;
    if (decoded is Map<String, dynamic>) {
      final error = decoded['error'];
      if (error is Map<String, dynamic>) {
        message = error['message'] as String?;
      } else if (error is String) {
        message = error;
      }
      final errors = decoded['errors'];
      if (message == null && errors is List && errors.isNotEmpty) {
        message = errors
            .map(
              (e) => e is Map<String, dynamic>
                  ? (e['message'] as String? ?? e['field']?.toString() ?? '')
                  : e.toString(),
            )
            .join(', ');
      }
    }
    throw CostSheetApiException(
      status,
      message ?? 'Request failed with status $status',
    );
  }

  void close() {
    _client.close();
    _authApi.close();
  }
}
