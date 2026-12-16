import 'dart:async';

import 'package:flutter/material.dart';

import '../../../model/sourcing/sourcing_models.dart';
import '../../../services/fetchapi.dart';
import '../../../theme/app_colors.dart';
import '../../../widgets/search_widget.dart';
import '../../../widgets/selecting_and_copying_text.dart';

/// Opens the "System Suggest Suppliers" popup for bidding event [eventId]: the
/// approved internal and external suppliers in its items' Item Category — the ones
/// the items' buyers nominate first (tagged "Nominated"), then the ones used
/// for the same items before, then all of them — each with its categories
/// (backend2 GET /bidding-events/:id/supplier-suggestions). Tapping a row
/// selects or clears that supplier; closing the popup returns the changes.
class SupplierInvitationChanges {
  final List<int> added;
  final List<int> removed;

  /// The names of the [added] suppliers, by id (for a page that keeps the
  /// picks itself until its bid is saved).
  final Map<int, String> addedNames;

  const SupplierInvitationChanges({
    required this.added,
    required this.removed,
    this.addedNames = const {},
  });
}

///
/// With no bid yet, pass [groupId] (one Item's Groups group) or [itemId] (one
/// USN Pool line) instead of [eventId]: the suggestions then come from that
/// group's or USN's items, and [alreadyInvited] are the suppliers the page has
/// already picked (kept on the page until the bid is saved), shown ticked like
/// an invited supplier.
Future<SupplierInvitationChanges?> showSystemSuggestSuppliersPopup(
  BuildContext context, {
  required FetchApi api,
  int eventId = 0,
  int groupId = 0,
  int itemId = 0,
  Set<int> alreadyInvited = const {},
}) => showDialog<SupplierInvitationChanges>(
  context: context,
  builder: (_) => _SystemSuggestSuppliersPopup(
    api: api,
    eventId: eventId,
    groupId: groupId,
    itemId: itemId,
    alreadyInvited: alreadyInvited,
  ),
);

class _SystemSuggestSuppliersPopup extends StatefulWidget {
  final FetchApi api;
  final int eventId;
  final int groupId;
  final int itemId;
  final Set<int> alreadyInvited;

  const _SystemSuggestSuppliersPopup({
    required this.api,
    required this.eventId,
    required this.groupId,
    required this.itemId,
    required this.alreadyInvited,
  });

  @override
  State<_SystemSuggestSuppliersPopup> createState() =>
      _SystemSuggestSuppliersPopupState();
}

class _SystemSuggestSuppliersPopupState
    extends State<_SystemSuggestSuppliersPopup> {
  static const _border = Color(0xFFE6E6E6);
  static const _text = Color(0xFF2F2F2F);
  static const _muted = Color(0xFF707070);
  static const _pageSize = 50;

  String _query = '';
  Timer? _searchDebounce;

  /// Bumped on every load, so an answer to an older search is ignored.
  int _request = 0;

  List<SuggestedSupplier> _nominated = const [];
  List<SuggestedSupplier> _repeat = const [];
  List<SuggestedSupplier> _all = const [];
  int _allTotal = 0;
  int _page = 1;
  bool _loading = true;
  bool _loadingMore = false;
  String? _error;

  /// Ticked suppliers, by supplier id (a supplier in both lists is one tick).
  /// Suppliers already invited are not in here: they always show ticked.
  final Map<int, String> _selected = {};
  final Set<int> _removed = {};

  bool get _small => MediaQuery.sizeOf(context).width < 720;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    super.dispose();
  }

  /// One page of the suggestions: a saved bid's, or — with no bid yet — the
  /// group's or the USN's.
  Future<SupplierSuggestions> _fetch({int page = 1}) {
    if (widget.eventId != 0) {
      return widget.api.fetchSupplierSuggestions(
        widget.eventId,
        search: _query,
        page: page,
        pageSize: _pageSize,
      );
    }
    if (widget.groupId != 0) {
      return widget.api.fetchGroupSupplierSuggestions(
        widget.groupId,
        search: _query,
        page: page,
        pageSize: _pageSize,
      );
    }
    return widget.api.fetchUnsSupplierSuggestions(
      widget.itemId,
      search: _query,
      page: page,
      pageSize: _pageSize,
    );
  }

  /// Already invited: to the saved bid, or picked on the page before it.
  bool _isInvited(SuggestedSupplier s) =>
      s.invited || widget.alreadyInvited.contains(s.supplierId);

  Future<void> _load() async {
    final request = ++_request;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final result = await _fetch();
      if (!mounted || request != _request) return;
      setState(() {
        _nominated = result.nominated;
        _repeat = result.repeat;
        _all = result.all.items;
        _allTotal = result.all.totalCount;
        _page = 1;
      });
    } catch (e) {
      if (mounted && request == _request) setState(() => _error = '$e');
    } finally {
      if (mounted && request == _request) setState(() => _loading = false);
    }
  }

  Future<void> _loadMore() async {
    if (_loadingMore) return;
    final request = _request;
    setState(() => _loadingMore = true);
    try {
      final result = await _fetch(page: _page + 1);
      if (!mounted || request != _request) return;
      setState(() {
        _all = [..._all, ...result.all.items];
        _allTotal = result.all.totalCount;
        _page += 1;
      });
    } catch (e) {
      if (mounted && request == _request) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  void _onSearch(String value) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 300), () {
      if (!mounted) return;
      _query = value;
      _load();
    });
  }

  void _close() {
    if (_selected.isEmpty && _removed.isEmpty) {
      Navigator.of(context).pop();
      return;
    }
    Navigator.of(context).pop(
      SupplierInvitationChanges(
        added: _selected.keys.toList(),
        removed: _removed.toList(),
        addedNames: Map.of(_selected),
      ),
    );
  }

  void _toggleSupplier(SuggestedSupplier supplier) => setState(() {
    if (_isInvited(supplier)) {
      if (_removed.contains(supplier.supplierId)) {
        _removed.remove(supplier.supplierId);
      } else {
        _removed.add(supplier.supplierId);
      }
    } else if (_selected.containsKey(supplier.supplierId)) {
      _selected.remove(supplier.supplierId);
    } else {
      _selected[supplier.supplierId] = supplier.supplierName;
    }
  });

  TextStyle _style(double size, FontWeight weight, Color color) => TextStyle(
    fontSize: size,
    fontWeight: weight,
    height: 1.2,
    letterSpacing: 0,
    color: color,
  );

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: AppColors.surface,
      insetPadding: EdgeInsets.all(_small ? 8 : 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
      clipBehavior: Clip.antiAlias,
      child: SizedBox(
        width: 820,
        height: (MediaQuery.sizeOf(context).height - (_small ? 16 : 48)).clamp(
          300.0,
          850.0,
        ),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildHeader(),
              const SizedBox(height: 12),
              Expanded(child: _buildBody()),
            ],
          ),
        ),
      ),
    );
  }

  Widget _card({required Widget child, EdgeInsets? padding}) => Container(
    padding: padding ?? const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(4),
      boxShadow: const [
        BoxShadow(
          color: Color(0x14000000),
          offset: Offset(0, 1),
          blurRadius: 3,
        ),
      ],
    ),
    child: child,
  );

  Widget _buildHeader() => _card(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
    child: Row(
      children: [
        Expanded(
          child: SelectableOverflowText(
            'Bid Request:',
            style: _style(16, FontWeight.w500, _text),
          ),
        ),
        InkWell(
          onTap: _close,
          child: const Icon(Icons.close, size: 20, color: _text),
        ),
      ],
    ),
  );

  Widget _buildBody() {
    return _card(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LayoutBuilder(
            builder: (context, constraints) => SearchWidget(
              hintText: 'Search by supplier name',
              width: constraints.maxWidth,
              height: 40,
              compact: false,
              onChanged: _onSearch,
            ),
          ),
          const SizedBox(height: 14),
          Expanded(child: _buildList()),
        ],
      ),
    );
  }

  Widget _buildList() {
    if (_loading && _nominated.isEmpty && _repeat.isEmpty && _all.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(32),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (_error != null &&
        _nominated.isEmpty &&
        _repeat.isEmpty &&
        _all.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(24),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Could not load the suppliers',
                style: _style(14, FontWeight.w500, _text),
              ),
              const SizedBox(height: 6),
              Text(
                _error!,
                textAlign: TextAlign.center,
                style: _style(12, FontWeight.w400, _muted),
              ),
              const SizedBox(height: 8),
              TextButton(onPressed: _load, child: const Text('Retry')),
            ],
          ),
        ),
      );
    }
    return ListView(
      children: [
        // A new search is loading: the last results stay until it answers.
        if (_loading) const LinearProgressIndicator(minHeight: 2),
        // The suppliers the items' buyers nominate (#1853e): suggested
        // first, but any approved supplier below may be invited as well.
        if (_nominated.isNotEmpty) ...[
          _sectionHeader('NOMINATED SUPPLIERS'),
          for (var i = 0; i < _nominated.length; i++)
            _supplierRow(_nominated[i], divider: true),
          const SizedBox(height: 10),
        ],
        if (_repeat.isNotEmpty) ...[
          _sectionHeader('REPEAT ITEMS ORDER, SUPPLIERS'),
          for (var i = 0; i < _repeat.length; i++)
            _supplierRow(_repeat[i], divider: true),
          const SizedBox(height: 10),
        ],
        if (_all.isNotEmpty) ...[
          _sectionHeader('ALL SUPPLIER'),
          for (var i = 0; i < _all.length; i++)
            _supplierRow(_all[i], divider: i < _all.length - 1),
          if (_all.length < _allTotal)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Center(
                child: _loadingMore
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : TextButton(
                        onPressed: _loadMore,
                        child: Text('Load more ($_allTotal in all)'),
                      ),
              ),
            ),
        ],
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              'Could not load more: $_error',
              style: _style(12, FontWeight.w400, const Color(0xFFD32F2F)),
            ),
          ),
        if (_nominated.isEmpty && _repeat.isEmpty && _all.isEmpty)
          Padding(
            padding: const EdgeInsets.all(24),
            child: Center(
              child: Text(
                _query.trim().isEmpty
                    ? 'No approved supplier for this category'
                    : 'No suppliers found',
                style: _style(14, FontWeight.w400, _muted),
              ),
            ),
          ),
      ],
    );
  }

  Widget _sectionHeader(String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        children: [
          Expanded(
            child: SelectableOverflowText(
              title,
              style: _style(13, FontWeight.w500, _muted),
            ),
          ),
        ],
      ),
    );
  }

  /// The tag on a supplier the items' buyers nominate.
  Widget _nominatedTag() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(
        color: const Color(0xFFE8F5E9),
        border: Border.all(color: const Color(0xFF66BB6A)),
        borderRadius: BorderRadius.circular(3),
      ),
      child: Text(
        'Nominated',
        style: _style(10, FontWeight.w500, const Color(0xFF2E7D32)),
      ),
    );
  }

  Widget _supplierRow(SuggestedSupplier s, {required bool divider}) {
    final selected = _isInvited(s)
        ? !_removed.contains(s.supplierId)
        : _selected.containsKey(s.supplierId);
    return InkWell(
      onTap: () => _toggleSupplier(s),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 120),
        padding: const EdgeInsets.symmetric(vertical: 9),
        decoration: BoxDecoration(
          color: selected ? const Color(0xFFF2F7FF) : Colors.transparent,
          border: divider
              ? const Border(bottom: BorderSide(color: _border))
              : null,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            ClipOval(
              child: Image.asset(
                'assets/images/profile .png',
                width: 38,
                height: 38,
                fit: BoxFit.cover,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              // One group per supplier: a drag selects (and Ctrl+C copies) its
              // name, rating and categories, never the next supplier.
              child: SelectableTextGroup(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: SelectableOverflowText(
                            s.supplierName,
                            style: _style(14, FontWeight.w500, _text),
                          ),
                        ),
                        if (s.nominated) ...[
                          const SizedBox(width: 6),
                          _nominatedTag(),
                        ],
                        // Suppliers are not rated yet: no star without one.
                        if (s.rating != null) ...[
                          const SizedBox(width: 4),
                          const Icon(
                            Icons.star,
                            size: 13,
                            color: Color(0xFFF59E0B),
                          ),
                          const SizedBox(width: 2),
                          Text(
                            s.rating!.toStringAsFixed(1),
                            style: _style(11, FontWeight.w500, _text),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 4),
                    Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        Text(
                          'Category:',
                          style: _style(13, FontWeight.w400, _muted),
                        ),
                        if (s.categories.isEmpty)
                          Text('-', style: _style(13, FontWeight.w400, _muted)),
                        for (final c in s.categories)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFDDDDDD),
                              borderRadius: BorderRadius.circular(3),
                            ),
                            child: Text(
                              c,
                              style: _style(11, FontWeight.w500, _text),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
