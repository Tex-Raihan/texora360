import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_text_styles.dart';
import '../utility/responsive.dart';

class OpenTaskItem {
  const OpenTaskItem({
    required this.csNumber,
    required this.buyer,
    required this.style,
    required this.orderQty,
    required this.itemName,
    required this.createDate,
    required this.dueSince,
    required this.assignedTo,
    required this.status,
    this.imageUrl = '',
    this.onTap,
  });

  /// Opens the task (e.g. the order to fill in) — null for the mock rows.
  final VoidCallback? onTap;
  final String csNumber;
  final String buyer;
  final String style;
  final String orderQty;
  final String itemName;
  final String createDate;
  final String dueSince;
  final String assignedTo;
  final String status;
  final String imageUrl;
}

/// Dashboard Open Tasks panel, including its category tabs and task table.
class OpenTaskWidget extends StatefulWidget {
  const OpenTaskWidget({
    super.key,
    this.title = 'Open Tasks',
    this.totalLabel = 'Total task 888',
    this.tabs = defaultTabs,
    this.selectedTab = 0,
    this.tasks = _defaultTasks,
    this.height = 419,
    this.onTabSelected,
    this.onViewAll,
    this.liveTabs = const {},
  });

  final String title;
  final String totalLabel;
  final List<String> tabs;
  final int selectedTab;
  final List<OpenTaskItem> tasks;
  final double height;
  final ValueChanged<int>? onTabSelected;
  final VoidCallback? onViewAll;

  /// Tabs backed by real data, keyed by tab label. A tab listed here shows
  /// its own rows, column labels and count instead of the [tasks]
  /// placeholder rows the other tabs still use.
  final Map<String, OpenTaskTabData> liveTabs;

  @override
  State<OpenTaskWidget> createState() => _OpenTaskWidgetState();

  /// Column labels of the placeholder [tasks] table.
  static const defaultColumns = [
    'CS number',
    'Buyer',
    'Style',
    'Order Qty',
    'Item Name',
    'Create date',
    'Due Since',
    'Assigned To',
    'Costing Pending',
  ];

  /// The panel's tabs; a page can pass its own list with extra tabs added.
  static const defaultTabs = [
    'Order Breakdown',
    'Cost Sheet',
    'Booking (RM)',
    'PI',
    'PO',
    'Sample',
    'T&A Tracker',
    'Shipment',
  ];
  static const _tabWidths = [
    150.0,
    99.0,
    115.0,
    60.0,
    60.0,
    78.0,
    116.0,
    100.0,
  ];

  static const _defaultTasks = [
    OpenTaskItem(
      csNumber: 'G26-585',
      buyer: 'Bluehaze',
      style: 'AFG-LW CK86',
      orderQty: '3000',
      itemName: 'Polyester',
      createDate: '15 Dec 2026',
      dueSince: '120',
      assignedTo: 'Joybordhan',
      status: 'Pending',
    ),
    OpenTaskItem(
      csNumber: 'G27-586',
      buyer: 'Redmist',
      style: 'AFG-LW CK87',
      orderQty: '1500',
      itemName: 'Cotton',
      createDate: '15 Dec 2026',
      dueSince: '66',
      assignedTo: 'Arif',
      status: 'Not Submitted',
    ),
    OpenTaskItem(
      csNumber: 'G28-587',
      buyer: 'Greenwave',
      style: 'AFG-LW CK88',
      orderQty: '2500',
      itemName: 'Nylon',
      createDate: '15 Dec 2026',
      dueSince: '10',
      assignedTo: 'Nadia',
      status: 'Pending',
    ),
    OpenTaskItem(
      csNumber: 'G29-588',
      buyer: 'Sunset Gold',
      style: 'AFG-LW CK89',
      orderQty: '4000',
      itemName: 'Wool',
      createDate: '12 Jan 2027',
      dueSince: '158',
      assignedTo: 'Tanvir',
      status: 'Pending',
    ),
    OpenTaskItem(
      csNumber: 'G30-589',
      buyer: 'Ocean Blue',
      style: 'AFG-LW CK90',
      orderQty: '3500',
      itemName: 'Silk',
      createDate: '12 Jan 2027',
      dueSince: '14',
      assignedTo: 'Sabrina',
      status: 'Not Submitted',
    ),
  ];
}

/// The real rows of one [OpenTaskWidget] tab (see [OpenTaskWidget.liveTabs]).
class OpenTaskTabData {
  const OpenTaskTabData({
    required this.tasks,
    this.columns = OpenTaskWidget.defaultColumns,
    this.loading = false,
    this.emptyMessage = 'No pending tasks',
    this.simple = false,
  });

  final List<OpenTaskItem> tasks;

  /// Nine labels, one per [OpenTaskItem] column in order — unless [simple]
  /// is set, where it is the 4 labels [csNumber, buyer, style, status].
  final List<String> columns;
  final bool loading;
  final String emptyMessage;

  /// A tab with only a handful of real fields (e.g. Price Approval's USN,
  /// CS number, item and status) draws as the same compact, flex-based
  /// table as [ProcessBottlenecksWidget] instead of the 9-column grid with
  /// mostly-blank cells.
  final bool simple;
}

class _OpenTaskWidgetState extends State<OpenTaskWidget> {
  late int _selectedTab;

  @override
  void initState() {
    super.initState();
    _selectedTab = widget.selectedTab;
  }

  void _selectTab(int index) {
    setState(() => _selectedTab = index);
    widget.onTabSelected?.call(index);
  }

  @override
  Widget build(BuildContext context) {
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;
    // At laptop scale the header, tabs and five 44px rows total 349px.
    // Keeping the panel at that natural height removes the unused strip
    // beneath the final row while desktop keeps its original 419px design.
    final panelHeight = isLaptop && widget.height == 419
        ? 349.0
        : widget.height;
    final panelPadding = isLaptop ? 12.0 : 16.0;
    final contentGap = isLaptop ? 8.0 : 16.0;
    final tabHeight = isLaptop ? 30.0 : 34.0;
    final live = _selectedTab < widget.tabs.length
        ? widget.liveTabs[widget.tabs[_selectedTab]]
        : null;
    final tasks = live?.tasks ?? widget.tasks;
    final totalLabel = live == null
        ? widget.totalLabel
        : 'Total task ${live.tasks.length}';
    return _OpenTaskPanel(
      height: panelHeight,
      verticalPadding: panelPadding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: EdgeInsets.symmetric(horizontal: panelPadding),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: widget.title,
                        style: TextStyle(
                          fontSize: isLaptop ? 14 : 18,
                          height: 1.2,
                          fontWeight: isLaptop
                              ? FontWeight.w600
                              : FontWeight.w500,
                          color: Color(0xFF2F2F2F),
                        ),
                      ),
                      TextSpan(
                        text: ' ($totalLabel)',
                        style: TextStyle(
                          fontSize: isLaptop ? 12 : 14,
                          height: 1.2,
                          fontWeight: FontWeight.w400,
                          color: Color(0xFF707070),
                        ),
                      ),
                    ],
                  ),
                ),
                SizedBox(height: contentGap),
                SizedBox(
                  height: tabHeight,
                  child: Row(
                    children: [
                      Expanded(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Row(
                            children: [
                              for (
                                var index = 0;
                                index < widget.tabs.length;
                                index++
                              ) ...[
                                _TaskTab(
                                  label: widget.tabs[index],
                                  width:
                                      index < OpenTaskWidget._tabWidths.length
                                      ? OpenTaskWidget._tabWidths[index]
                                      : null,
                                  active: index == _selectedTab,
                                  showBadge: true,
                                  badgeText: _badgeText(widget.tabs[index]),
                                  height: tabHeight,
                                  fontSize: isLaptop ? 12 : 14,
                                  onTap: () => _selectTab(index),
                                ),
                                if (index != widget.tabs.length - 1)
                                  const SizedBox(width: 8),
                              ],
                            ],
                          ),
                        ),
                      ),
                      SizedBox(width: isLaptop ? 6 : 8),
                      InkWell(
                        onTap: widget.onViewAll,
                        borderRadius: BorderRadius.circular(6),
                        child: Container(
                          width: 78,
                          height: tabHeight,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            'View All',
                            style: TextStyle(
                              fontSize: isLaptop ? 12 : 14,
                              height: 1.2,
                              fontWeight: FontWeight.w500,
                              color: AppColors.buttonBg,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          SizedBox(height: contentGap),
          if (live != null && live.simple)
            _ProcessBottleneckHeader(
              compact: isLaptop,
              columns: live.columns.length >= 5
                  ? [
                      live.columns[0],
                      live.columns[1],
                      live.columns[2],
                      live.columns[3],
                      'Image',
                      live.columns[4],
                    ]
                  : [
                      live.columns[0],
                      live.columns[1],
                      live.columns[2],
                      'Image',
                      live.columns[3],
                    ],
            )
          else
            _OpenTaskHeader(
              compact: isLaptop,
              columns: live?.columns ?? OpenTaskWidget.defaultColumns,
              sevenColumns: live?.columns.length == 7,
            ),
          SizedBox(
            height: isLaptop ? 220 : 250,
            child: live != null && (live.loading || live.tasks.isEmpty)
                ? Center(
                    child: live.loading
                        ? const CircularProgressIndicator(strokeWidth: 2)
                        : Text(
                            live.emptyMessage,
                            style: AppTextStyles.dashboardTableData.copyWith(
                              fontSize: isLaptop ? 10 : null,
                              color: const Color(0xFF707070),
                            ),
                          ),
                  )
                : live != null && live.simple
                ? ListView.builder(
                    itemCount: tasks.length,
                    itemBuilder: (context, index) => _ProcessBottleneckRow(
                      item: ProcessBottleneckItem(
                        csNumber: tasks[index].csNumber,
                        submitDate: tasks[index].buyer,
                        style: tasks[index].style,
                        status: tasks[index].status,
                        imageUrl: tasks[index].imageUrl,
                        extra: live.columns.length >= 5
                            ? tasks[index].assignedTo
                            : null,
                      ),
                      showBottomBorder: index != tasks.length - 1,
                      compact: isLaptop,
                    ),
                  )
                : ListView.builder(
                    // Real task lists can run past the five rows that fit,
                    // so they scroll; the placeholder rows never do.
                    physics: live == null
                        ? const NeverScrollableScrollPhysics()
                        : null,
                    itemCount: tasks.length,
                    itemBuilder: (context, index) => _OpenTaskRow(
                      item: tasks[index],
                      showBottomBorder: index != tasks.length - 1,
                      compact: isLaptop,
                      sevenColumns: live?.columns.length == 7,
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  /// A live tab's badge shows its real count; the placeholder tabs keep
  /// the design's '99+'.
  String _badgeText(String tab) {
    final live = widget.liveTabs[tab];
    if (live == null) return '99+';
    final n = live.tasks.length;
    return n > 99 ? '99+' : '$n';
  }
}

/// Process Bottlenecks uses the same dashboard panel, tab, badge and table
/// building blocks as [OpenTaskWidget]. Only its columns and row data differ.
class ProcessBottlenecksWidget extends StatefulWidget {
  const ProcessBottlenecksWidget({
    super.key,
    this.title = 'Process Bottlenecks',
    this.totalLabel = 'Total Listing 888',
    this.tabs = _defaultTabs,
    this.selectedTab = 0,
    this.items = _defaultItems,
    this.height = 282,
    this.onTabSelected,
    this.onViewAll,
    this.liveTabs = const {},
  });

  final String title;
  final String totalLabel;
  final List<String> tabs;
  final int selectedTab;
  final List<ProcessBottleneckItem> items;
  final double height;
  final ValueChanged<int>? onTabSelected;
  final VoidCallback? onViewAll;

  /// Tabs backed by real data, keyed by tab label — see
  /// [OpenTaskWidget.liveTabs]. A tab listed here shows its own rows instead
  /// of the [items] placeholder rows the other tabs still use.
  final Map<String, ProcessBottleneckTabData> liveTabs;

  @override
  State<ProcessBottlenecksWidget> createState() =>
      _ProcessBottlenecksWidgetState();

  static const _defaultTabs = [
    'Cost Sheet',
    'Price Approvals',
    'PI',
    'PO',
    'Line Allocation',
  ];
  // These widths leave the shared 14px tab label at its natural size.
  static const _tabWidths = [99.0, 132.0, 60.0, 60.0, 128.0];

  /// Column labels of the placeholder table: CS number, submit date, style,
  /// image, status.
  static const defaultColumns = [
    'CS number',
    'CS Submit date',
    'Style',
    'Image',
    'Status',
  ];

  static const _defaultItems = [
    ProcessBottleneckItem(
      csNumber: 'G26-585',
      submitDate: '15 Dec 2026',
      style: 'AFG-LW CK86',
      status: 'waiting for the CEO',
    ),
    ProcessBottleneckItem(
      csNumber: 'G27-586',
      submitDate: '15 Dec 2026',
      style: 'AFG-LW CK87',
      status: 'waiting for the Audit',
    ),
    ProcessBottleneckItem(
      csNumber: 'G28-587',
      submitDate: '15 Dec 2026',
      style: 'AFG-LW CK88',
      status: 'waiting for the CEO',
    ),
    ProcessBottleneckItem(
      csNumber: 'G29-588',
      submitDate: '15 Dec 2026',
      style: 'AFG-LW CK89',
      status: 'waiting for the IE',
    ),
    ProcessBottleneckItem(
      csNumber: 'G30-589',
      submitDate: '15 Dec 2026',
      style: 'AFG-LW CK90',
      status: 'waiting for the CEO',
    ),
  ];
}

/// The real rows of one [ProcessBottlenecksWidget] tab (see
/// [ProcessBottlenecksWidget.liveTabs]).
class ProcessBottleneckTabData {
  const ProcessBottleneckTabData({
    required this.items,
    this.columns = ProcessBottlenecksWidget.defaultColumns,
    this.loading = false,
    this.emptyMessage = 'Nothing waiting',
  });

  final List<ProcessBottleneckItem> items;

  /// 5 labels, one per column: CS number, submit date, style, image, status.
  final List<String> columns;
  final bool loading;
  final String emptyMessage;
}

class _ProcessBottlenecksWidgetState extends State<ProcessBottlenecksWidget> {
  late int _selectedTab;

  @override
  void initState() {
    super.initState();
    _selectedTab = widget.selectedTab;
  }

  void _selectTab(int index) {
    setState(() => _selectedTab = index);
    widget.onTabSelected?.call(index);
  }

  /// A live tab's badge shows its real count; the placeholder tabs keep
  /// the design's '99+'.
  String _badgeText(String tab) {
    final live = widget.liveTabs[tab];
    if (live == null) return '99+';
    final n = live.items.length;
    return n > 99 ? '99+' : '$n';
  }

  @override
  Widget build(BuildContext context) {
    final isLaptop = Responsive.isLaptop(context);
    final panelPadding = isLaptop ? 12.0 : 16.0;
    final contentGap = isLaptop ? 8.0 : 16.0;
    final tabHeight = isLaptop ? 30.0 : 34.0;
    final live = _selectedTab < widget.tabs.length
        ? widget.liveTabs[widget.tabs[_selectedTab]]
        : null;
    final items = live?.items ?? widget.items;
    final totalLabel = live == null
        ? widget.totalLabel
        : 'Total Listing ${live.items.length}';
    return _OpenTaskPanel(
      height: widget.height,
      verticalPadding: isLaptop ? 12 : 12.5,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: EdgeInsets.symmetric(horizontal: panelPadding),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: widget.title,
                        style: TextStyle(
                          fontSize: isLaptop ? 14 : 18,
                          height: 1.2,
                          fontWeight: isLaptop
                              ? FontWeight.w600
                              : FontWeight.w500,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      TextSpan(
                        text: ' ($totalLabel)',
                        style: TextStyle(
                          fontSize: isLaptop ? 12 : 14,
                          height: 1.2,
                          fontWeight: FontWeight.w400,
                          color: AppColors.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                SizedBox(height: contentGap),
                SizedBox(
                  height: tabHeight,
                  child: Row(
                    children: [
                      Expanded(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Row(
                            children: [
                              for (
                                var index = 0;
                                index < widget.tabs.length;
                                index++
                              ) ...[
                                _TaskTab(
                                  label: widget.tabs[index],
                                  width:
                                      index <
                                          ProcessBottlenecksWidget
                                              ._tabWidths
                                              .length
                                      ? ProcessBottlenecksWidget
                                            ._tabWidths[index]
                                      : null,
                                  active: index == _selectedTab,
                                  showBadge: true,
                                  badgeText: _badgeText(widget.tabs[index]),
                                  height: tabHeight,
                                  fontSize: isLaptop ? 12 : 14,
                                  onTap: () => _selectTab(index),
                                ),
                                if (index != widget.tabs.length - 1)
                                  const SizedBox(width: 8),
                              ],
                            ],
                          ),
                        ),
                      ),
                      SizedBox(width: isLaptop ? 6 : 8),
                      _ViewAllButton(
                        onTap: widget.onViewAll,
                        compact: isLaptop,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          SizedBox(height: contentGap),
          _ProcessBottleneckHeader(
            compact: isLaptop,
            columns: live?.columns ?? ProcessBottlenecksWidget.defaultColumns,
            withoutImage: live?.columns.length == 5 &&
                live?.columns[3] == 'Item Description',
          ),
          SizedBox(
            height: isLaptop ? 220 : 250,
            child: live != null && (live.loading || live.items.isEmpty)
                ? Center(
                    child: live.loading
                        ? const CircularProgressIndicator(strokeWidth: 2)
                        : Text(
                            live.emptyMessage,
                            style: AppTextStyles.dashboardTableData.copyWith(
                              fontSize: isLaptop ? 10 : null,
                              color: const Color(0xFF707070),
                            ),
                          ),
                  )
                : ListView.builder(
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: items.length,
                    itemBuilder: (context, index) => _ProcessBottleneckRow(
                      item: items[index],
                      showBottomBorder: index != items.length - 1,
                      compact: isLaptop,
                      combineStyleAndImage: live?.columns.length == 4,
                      hideImage: live?.columns.length == 5 &&
                          live?.columns[3] == 'Item Description',
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

class ProcessBottleneckItem {
  const ProcessBottleneckItem({
    required this.csNumber,
    required this.submitDate,
    required this.style,
    required this.status,
    this.imageUrl = '',
    this.extra,
  });

  final String csNumber;
  final String submitDate;
  final String style;
  final String status;
  final String imageUrl;

  /// A 6th cell's text (e.g. an approved date), inserted before the image;
  /// null for tabs with just the 5 default columns.
  final String? extra;
}

class _OpenTaskPanel extends StatelessWidget {
  const _OpenTaskPanel({
    required this.child,
    required this.height,
    this.verticalPadding = 16,
  });
  final Widget child;
  final double height;
  final double verticalPadding;

  @override
  Widget build(BuildContext context) => Container(
    height: height,
    padding: EdgeInsets.symmetric(vertical: verticalPadding),
    decoration: BoxDecoration(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(8),
      boxShadow: const [
        BoxShadow(
          color: Color(0x1A000000),
          offset: Offset(0, 2),
          blurRadius: 6,
        ),
      ],
    ),
    child: child,
  );
}

class _ViewAllButton extends StatelessWidget {
  const _ViewAllButton({this.onTap, this.compact = false});

  final VoidCallback? onTap;
  final bool compact;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    borderRadius: BorderRadius.circular(6),
    child: Container(
      width: compact ? 66 : 78,
      height: compact ? 30 : 34,
      alignment: Alignment.center,
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(6)),
      child: Text(
        'View All',
        style: TextStyle(
          fontSize: compact ? 12 : 14,
          height: 1.2,
          fontWeight: FontWeight.w500,
          color: AppColors.buttonBg,
        ),
      ),
    ),
  );
}

class _TaskTab extends StatelessWidget {
  const _TaskTab({
    required this.label,
    this.width,
    required this.active,
    required this.showBadge,
    this.height = 34,
    this.fontSize = 14,
    this.onTap,
    this.badgeText = '99+',
  });
  final String label;
  final double? width;
  final bool active;
  final bool showBadge;
  final String badgeText;
  final double height;
  final double fontSize;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: width,
    height: height,
    child: Stack(
      clipBehavior: Clip.none,
      children: [
        InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(6),
          child: Container(
            height: height,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            alignment: active ? Alignment.centerLeft : Alignment.center,
            decoration: BoxDecoration(
              color: active ? const Color(0x4D000000) : Colors.white,
              borderRadius: BorderRadius.circular(6),
              border: active
                  ? null
                  : Border.all(color: const Color(0x1A000000)),
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: active ? Alignment.centerLeft : Alignment.center,
              child: Text(
                label,
                style: TextStyle(
                  fontSize: fontSize,
                  height: 1.2,
                  fontWeight: FontWeight.w500,
                  color: Color(0xFF2F2F2F),
                ),
                maxLines: 1,
              ),
            ),
          ),
        ),
        if (showBadge)
          Positioned(top: -8, right: 0, child: _CountBadge(text: badgeText)),
      ],
    ),
  );
}

class _CountBadge extends StatelessWidget {
  const _CountBadge({this.text = '99+'});
  final String text;
  @override
  Widget build(BuildContext context) => Container(
    width: 28,
    height: 16,
    alignment: Alignment.center,
    decoration: const BoxDecoration(
      color: Color(0xFFFF3030),
      borderRadius: BorderRadius.all(Radius.circular(999)),
    ),
    child: Text(
      text,
      style: const TextStyle(
        fontSize: 10,
        height: 1.2,
        color: Colors.white,
        fontWeight: FontWeight.w500,
      ),
    ),
  );
}

class _OpenTaskHeader extends StatelessWidget {
  const _OpenTaskHeader({
    required this.compact,
    this.columns = OpenTaskWidget.defaultColumns,
    this.sevenColumns = false,
  });

  final bool compact;
  final List<String> columns;
  final bool sevenColumns;

  @override
  Widget build(BuildContext context) => Container(
    height: compact ? 40 : 49,
    decoration: const BoxDecoration(
      color: AppColors.tableHeaderBg,
      border: Border(bottom: BorderSide(color: Color(0x0D000000))),
    ),
    child: LayoutBuilder(
      builder: (context, constraints) => SizedBox(
        width: constraints.maxWidth,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.center,
          child: SizedBox(
            width: 1020,
            height: compact ? 40 : 49,
            child: Row(
              children: [
                _OpenTaskHeaderCell(
                  columns[0],
                  width: sevenColumns ? 123.5 : 100,
                  compact: compact,
                ),
                _OpenTaskHeaderCell(
                  columns[1],
                  width: sevenColumns ? 123.5 : 100,
                  compact: compact,
                ),
                _OpenTaskHeaderCell(
                  columns[2],
                  width: sevenColumns ? 247 : 200,
                  compact: compact,
                ),
                _OpenTaskHeaderCell(
                  columns[3],
                  width: sevenColumns ? 123.5 : 100,
                  compact: compact,
                ),
                _OpenTaskHeaderCell(
                  columns[4],
                  width: sevenColumns ? 123.5 : 100,
                  compact: compact,
                ),
                _OpenTaskHeaderCell(
                  columns[5],
                  width: sevenColumns ? 123.5 : 100,
                  compact: compact,
                ),
                _OpenTaskHeaderCell(
                  columns[6],
                  width: sevenColumns ? 123.5 : 100,
                  compact: compact,
                ),
                if (!sevenColumns) ...[
                  _OpenTaskHeaderCell(columns[7], compact: compact),
                  _OpenTaskHeaderCell(columns[8], width: 120, compact: compact),
                ],
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class _ProcessBottleneckHeader extends StatelessWidget {
  const _ProcessBottleneckHeader({
    this.compact = false,
    this.columns = ProcessBottlenecksWidget.defaultColumns,
    this.withoutImage = false,
  });

  final bool compact;
  final List<String> columns;
  final bool withoutImage;

  /// 5 columns (CS number, submit date, style, image, status) or 6 with a
  /// Supplier column inserted before image.
  static const _flexes5 = [16, 24, 24, 16, 20];
  static const _flexes6 = [12, 16, 16, 16, 10, 20];

  @override
  Widget build(BuildContext context) {
    final flexes = withoutImage
        ? [16, 20, 24, 20, 20]
        : columns.length >= 6
        ? _flexes6
        : columns.length == 4
        ? [16, 24, 40, 20]
        : _flexes5;
    return Container(
      height: compact ? 40 : 49,
      decoration: const BoxDecoration(
        color: AppColors.tableHeaderBg,
        border: Border(bottom: BorderSide(color: Color(0x0D000000))),
      ),
      child: Row(
        children: [
          for (var i = 0; i < flexes.length; i++)
            _ProcessHeaderCell(columns[i], flex: flexes[i], compact: compact),
        ],
      ),
    );
  }
}

class _ProcessHeaderCell extends StatelessWidget {
  const _ProcessHeaderCell(
    this.label, {
    required this.flex,
    this.compact = false,
  });

  final String label;
  final int flex;
  final bool compact;

  @override
  Widget build(BuildContext context) => Expanded(
    flex: flex,
    child: Center(
      child: Text(
        label,
        style: AppTextStyles.sectionTitle.copyWith(
          fontSize: compact ? 10 : null,
        ),
        maxLines: 1,
      ),
    ),
  );
}

class _OpenTaskHeaderCell extends StatelessWidget {
  const _OpenTaskHeaderCell(
    this.label, {
    this.width = 100,
    this.compact = false,
  });

  final String label;
  final double width;
  final bool compact;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: width,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Align(
        alignment: Alignment.center,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            label,
            maxLines: 1,
            textAlign: TextAlign.center,
            style: AppTextStyles.sectionTitle.copyWith(
              fontSize: compact ? 10 : null,
            ),
          ),
        ),
      ),
    ),
  );
}

class _OpenTaskRow extends StatelessWidget {
  const _OpenTaskRow({
    required this.item,
    required this.showBottomBorder,
    this.compact = false,
    this.sevenColumns = false,
  });
  final OpenTaskItem item;
  final bool showBottomBorder;
  final bool compact;
  final bool sevenColumns;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: item.onTap,
    child: Container(
      height: compact ? 44 : 50,
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 10 : 16,
        vertical: compact ? 4 : 5,
      ),
      decoration: BoxDecoration(
        border: showBottomBorder
            ? const Border(bottom: BorderSide(color: Color(0x0D000000)))
            : null,
      ),
      child: Row(
        children: [
          _TaskCell(item.csNumber, flex: 10, compact: compact),
          _TaskCell(item.buyer, flex: 10, compact: compact),
          if (sevenColumns)
            _TaskCell(item.style, flex: 20, compact: compact)
          else
            Expanded(
              flex: 20,
              child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Padding(
                  padding: EdgeInsets.only(right: compact ? 4 : 6),
                  child: SizedBox(
                    width: compact ? 24 : 34,
                    height: compact ? 30 : 40,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(2),
                      child: item.imageUrl.isEmpty
                          ? _DashboardImagePlaceholder(compact: compact)
                          : Image.network(
                              item.imageUrl,
                              fit: BoxFit.cover,
                              errorBuilder: (_, _, _) =>
                                  _DashboardImagePlaceholder(compact: compact),
                            ),
                    ),
                  ),
                ),
                Flexible(
                  child: Text(
                    item.style,
                    style: AppTextStyles.dashboardTableData.copyWith(
                      fontSize: compact ? 10 : null,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
              ),
            ),
          _TaskCell(item.orderQty, flex: 10, compact: compact),
          _TaskCell(item.itemName, flex: 10, compact: compact),
          _TaskCell(item.createDate, flex: 10, compact: compact),
          _TaskCell(item.dueSince, flex: 10, compact: compact),
          if (!sevenColumns)
            _TaskCell(item.assignedTo, flex: 10, compact: compact),
          if (!sevenColumns)
            Expanded(
              flex: 12,
            child: Center(
              child: Text(
                '• ${item.status}',
                style: AppTextStyles.dashboardTableData.copyWith(
                  fontSize: compact ? 10 : null,
                  color: const Color(0xFFFF9D00),
                ),
                textAlign: TextAlign.center,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

class _ProcessBottleneckRow extends StatelessWidget {
  const _ProcessBottleneckRow({
    required this.item,
    required this.showBottomBorder,
    this.compact = false,
    this.combineStyleAndImage = false,
    this.hideImage = false,
  });

  final ProcessBottleneckItem item;
  final bool showBottomBorder;
  final bool compact;
  final bool combineStyleAndImage;
  final bool hideImage;

  @override
  Widget build(BuildContext context) => Container(
    height: compact ? 44 : 50,
    decoration: BoxDecoration(
      border: showBottomBorder
          ? const Border(bottom: BorderSide(color: Color(0x0D000000)))
          : null,
    ),
    child: Row(
      children: [
        _ProcessCell(
          item.csNumber,
          flex: item.extra == null ? 16 : 12,
          compact: compact,
        ),
        _ProcessCell(
          item.submitDate,
          flex: item.extra == null ? 24 : 16,
          compact: compact,
        ),
        if (combineStyleAndImage)
          Expanded(
            flex: 40,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _ProcessStyleImage(item: item, compact: compact),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    item.style,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.dashboardTableData.copyWith(
                      fontSize: compact ? 10 : null,
                    ),
                  ),
                ),
              ],
            ),
          )
        else
          _ProcessCell(
            item.style,
            flex: item.extra == null ? 24 : 16,
            compact: compact,
          ),
        if (item.extra != null)
          _ProcessCell(
            item.extra!.isEmpty ? '-' : item.extra!,
            flex: 16,
            compact: compact,
          ),
        if (!combineStyleAndImage && !hideImage)
          Expanded(
            flex: item.extra == null ? 16 : 10,
            child: _ProcessStyleImage(item: item, compact: compact),
          ),
        Expanded(
          flex: 20,
          child: Center(
            child: Text(
              '• ${item.status}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.dashboardTableData.copyWith(
                fontSize: compact ? 10 : null,
                color: const Color(0xFFFF9D00),
              ),
            ),
          ),
        ),
      ],
    ),
  );
}

class _ProcessStyleImage extends StatelessWidget {
  const _ProcessStyleImage({required this.item, required this.compact});

  final ProcessBottleneckItem item;
  final bool compact;

  @override
  Widget build(BuildContext context) => Center(
    child: ClipRRect(
      borderRadius: BorderRadius.circular(2),
      child: item.imageUrl.isEmpty
          ? _DashboardImagePlaceholder(compact: compact)
          : Image.network(
              item.imageUrl,
              width: compact ? 24 : 34,
              height: compact ? 30 : 40,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) =>
                  _DashboardImagePlaceholder(compact: compact),
            ),
    ),
  );
}

class _DashboardImagePlaceholder extends StatelessWidget {
  const _DashboardImagePlaceholder({required this.compact});

  final bool compact;

  @override
  Widget build(BuildContext context) => Container(
    width: compact ? 24 : 34,
    height: compact ? 30 : 40,
    color: AppColors.tableHeaderBg,
    alignment: Alignment.center,
    child: Icon(
      Icons.image_outlined,
      size: compact ? 14 : 18,
      color: AppColors.textMuted,
    ),
  );
}

class _ProcessCell extends StatelessWidget {
  const _ProcessCell(this.text, {required this.flex, this.compact = false});

  final String text;
  final int flex;
  final bool compact;

  @override
  Widget build(BuildContext context) => Expanded(
    flex: flex,
    child: Center(
      child: Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        textAlign: TextAlign.center,
        style: AppTextStyles.dashboardTableData.copyWith(
          fontSize: compact ? 10 : null,
        ),
      ),
    ),
  );
}

class _TaskCell extends StatelessWidget {
  const _TaskCell(this.text, {required this.flex, this.compact = false});
  final String text;
  final int flex;
  final bool compact;
  @override
  Widget build(BuildContext context) => Expanded(
    flex: flex,
    child: Center(
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: AppTextStyles.dashboardTableData.copyWith(
          fontSize: compact ? 10 : null,
        ),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    ),
  );
}
