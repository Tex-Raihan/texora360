# Texora 360 — Project Structure

> Flutter web application for garment order management.
> Stack: **Flutter 3 · Dart SDK ^3.11.5 · go_router 14 · provider 6 · Google Fonts (Inter)**

---

## Directory Tree

```
texora360/
├── assets/
│   ├── icons/          # PNG icon assets used by sidebar, widgets, costing activity
│   └── images/         # Product photos, background blobs, profile image
│
├── lib/
│   ├── main.dart               # App entry point, AppScrollBehavior, MaterialApp.router
│   │
│   ├── routes/
│   │   └── routes.dart         # GoRouter config — all named routes
│   │
│   ├── providers/
│   │   └── app_state_provider.dart   # ChangeNotifier for global UI state
│   │
│   ├── theme/
│   │   ├── app_colors.dart     # Central color palette (AppColors)
│   │   └── app_text_styles.dart # Central typography scale (AppTextStyles)
│   │
│   ├── models/                 # Pure Dart data models (no business logic)
│   │   ├── nav_item.dart
│   │   ├── order_model.dart
│   │   ├── forecast_row_model.dart
│   │   ├── cost_sheet_row_model.dart
│   │   ├── cost_details_model.dart
│   │   ├── draft_row_model.dart
│   │   ├── aborted_order_row_model.dart
│   │   ├── tna_row_model.dart
│   │   ├── monthly_status_model.dart
│   │   ├── chart_data_model.dart
│   │   ├── capacity_summary_model.dart
│   │   ├── capacity_heatmap_model.dart
│   │   ├── quarter_capacity_model.dart
│   │   └── performance_overview_model.dart
│   │
│   ├── data/                   # Static mock data (replaces API layer during dev)
│   │   ├── mock_orders.dart
│   │   ├── mock_forecast.dart
│   │   ├── mock_cost_sheets.dart
│   │   ├── mock_cost_details.dart
│   │   ├── mock_drafts.dart
│   │   ├── mock_aborted_orders.dart
│   │   ├── mock_tna.dart
│   │   ├── mock_tna_details.dart
│   │   ├── mock_order_form_options.dart
│   │   ├── mock_chart_data.dart
│   │   ├── mock_capacity_summary.dart
│   │   ├── mock_capacity_heatmap_data.dart
│   │   ├── mock_quarter_capacity_data.dart
│   │   └── mock_performance_overview_data.dart
│   │
│   ├── utility/
│   │   └── responsive.dart     # Breakpoint helpers
│   │
│   ├── widgets/                # Shared, reusable UI components (see Widget Catalog below)
│   │   ├── breadcrumb.dart
│   │   ├── buttons.dart
│   │   ├── capacity_heatmap_widget.dart
│   │   ├── capacity_summary_widget.dart
│   │   ├── clear_filters_button.dart
│   │   ├── collapsible_card_widget.dart
│   │   ├── costing_activity_widget.dart
│   │   ├── details_card_widget.dart
│   │   ├── dropdown_button_widget.dart
│   │   ├── file_upload_widget.dart
│   │   ├── filter_dropdown_widget.dart
│   │   ├── filter_widget.dart
│   │   ├── header_title.dart
│   │   ├── icon_widgets.dart
│   │   ├── input_form_fields.dart
│   │   ├── monthly_projection_chart.dart
│   │   ├── monthly_status_widget.dart
│   │   ├── page_layout.dart
│   │   ├── pagination_widget.dart
│   │   ├── performance_overview_widget.dart
│   │   ├── period_picker_widget.dart
│   │   ├── quarterly_capacity_chart.dart
│   │   ├── row_action_menu.dart
│   │   ├── search_widget.dart
│   │   ├── sidebar.dart
│   │   ├── stat_card_widget.dart
│   │   ├── toggle_button_widget.dart
│   │   └── universal_table_widget.dart   # ⭐ Single source-of-truth table
│   │
│   └── pages/
│       └── dev/                          # All feature pages (dev namespace)
│           ├── widgets_view/
│           │   └── widgets.dart          # 🛠 Widget catalog / dev showcase
│           │
│           ├── order_book/
│           │   ├── order_book_page.dart
│           │   ├── add_orders/
│           │   │   ├── new_order_page.dart
│           │   │   ├── repeat_order_page.dart
│           │   │   └── convert_costing_page.dart
│           │   ├── add_po/
│           │   │   └── add_po_page.dart
│           │   └── draft_list/
│           │       └── draft_list_page.dart
│           │
│           ├── order_forecast/
│           │   ├── order_forecast_page.dart
│           │   └── aborted_orders/
│           │       └── aborted_orders_page.dart
│           │
│           ├── tna/
│           │   ├── tna_page.dart
│           │   └── tna_details_page.dart
│           │
│           ├── cost_sheet/
│           │   ├── costsheet_list_page.dart
│           │   └── cost_details_page.dart
│           │
│           └── capacity_board/
│               └── capacity_board_page.dart
│
├── test/                   # Flutter unit / widget tests
├── web/                    # Flutter web target files
├── windows/                # Flutter Windows desktop target files
├── pubspec.yaml
└── analysis_options.yaml
```

---

## Routes

| Route path | Page widget |
|---|---|
| `/dev/order-book` | `OrderBookPage` |
| `/dev/order-book/drafts-list` | `DraftListPage` |
| `/dev/order-book/new-order` | `NewOrderPage` |
| `/dev/order-book/repeat-order` | `RepeatOrderPage` |
| `/dev/order-book/convert-costing` | `ConvertCostingPage` |
| `/dev/order-book/add-po` | `AddPoPage` |
| `/dev/tna` | `TnaPage` |
| `/dev/tna/details` | `TnaDetailsPage` |
| `/dev/order-forecast` | `OrderForecastPage` |
| `/dev/order-forecast/aborted-orders` | `AbortedOrdersPage` |
| `/dev/capacity-board` | `CapacityBoardPage` |
| `/dev/cost-sheet` | `CostsheetListPage` |
| `/dev/cost-sheet/details` | `CostDetailsPage` |
| `/dev/widgets-view` | `WidgetsViewPage` (dev only) |

---

## Widget Catalog (`lib/widgets/`)

> **Rule:** Every page **must** use widgets from this catalog.
> **Never** duplicate a widget that already exists here — extend the existing one instead.

### Layout & Shell

| Widget | File | Description |
|---|---|---|
| `PageLayout` | `page_layout.dart` | Full-screen scaffold with top-bar + sidebar + scrollable content slot |
| `Sidebar` | `sidebar.dart` | Left-nav with icon + label nav items, profile, logout |
| `HeaderTitle` | `header_title.dart` | h1-level page title text |
| `Breadcrumb` | `breadcrumb.dart` | Horizontal trail of navigation crumbs |

### Buttons

| Widget | File | Description |
|---|---|---|
| `PrimaryButton` | `buttons.dart` | Filled blue CTA (e.g. "+ Add Order") |
| `SecondaryButton` | `buttons.dart` | Outlined/grey button with optional leading icon |
| `TertiaryButton` | `buttons.dart` | Text-only link button |
| `AddOrderMenuButton` | `buttons.dart` | Split button that opens a dropdown menu |
| `ClearFiltersButton` | `clear_filters_button.dart` | Inline "Clear filters" text button |

### Icon Buttons

| Widget | File | Description |
|---|---|---|
| `NotificationIconButton` | `icon_widgets.dart` | Bell icon with red dot badge |
| `ChatIconButton` | `icon_widgets.dart` | Message/chat icon |
| `FeedbackDotIcon` | `icon_widgets.dart` | Feedback dot indicator |
| `DeleteIconButton` | `icon_widgets.dart` | Trash-bin icon button |
| `CircleAssetIconBadge` | `icon_widgets.dart` | Circular badge wrapping a PNG asset |

### Table — Universal (use for ALL tabular data)

> **All table UIs in the app use `universal_table_widget.dart`.**
> Do **not** create a new custom table widget — extend this file instead.

| Widget | File | Description |
|---|---|---|
| `UniversalTableWidget` | `universal_table_widget.dart` | Order Book table — configurable columns, rows, row actions |
| `CostSheetTableWidget` | `universal_table_widget.dart` | Cost Sheet list table (tappable rows) |
| `ForecastTableWidget` | `universal_table_widget.dart` | Order Forecast table with configurable column specs |
| `TnaDetailsTableWidget` | `universal_table_widget.dart` | T&A details grouped table |
| `AddTableRowsDialog` | `universal_table_widget.dart` | Pop-up dialog for adding rows to a collapsible section |
| `TableSelectField` | `universal_table_widget.dart` | Compact borderless dropdown cell for table rows |

### Form Inputs

| Widget | File | Description |
|---|---|---|
| `LabeledTextField` | `input_form_fields.dart` | Label + text input with optional suffix |
| `LabeledDateField` | `input_form_fields.dart` | Label + date picker input |
| `CurrencySuffix` | `input_form_fields.dart` | Currency selector suffix for monetary fields |
| `TableTextField` | `input_form_fields.dart` | Compact borderless text cell for table rows |

### Filters & Search

| Widget | File | Description |
|---|---|---|
| `SearchWidget` | `search_widget.dart` | Debounced search input with icon |
| `FilterDropdownWidget` | `filter_dropdown_widget.dart` | Single-value filter chip / dropdown |
| `ColumnFilterButton` | `filter_widget.dart` | Per-column sort + multi-select filter popup |
| `ColumnFilterIcon` | `filter_widget.dart` | Filter funnel icon toggling the filter popup |
| `ToggleButtonWidget` | `toggle_button_widget.dart` | Segmented toggle (e.g. Monthly / Quarterly) |
| `DropdownButtonWidget` | `dropdown_button_widget.dart` | Standalone dropdown button |

### Cards & Data Display

| Widget | File | Description |
|---|---|---|
| `StatCardWidget` | `stat_card_widget.dart` | KPI summary card with label + value |
| `ProductImageCard` | `stat_card_widget.dart` | Product thumbnail card |
| `DetailsCard` | `details_card_widget.dart` | Key-value info card (e.g. Buyer Details) |
| `CollapsibleCard` | `collapsible_card_widget.dart` | Expandable section card with + add action |
| `CostingActivityTimeline` | `costing_activity_widget.dart` | Vertical stepper for costing workflow history |

### File Upload

| Widget | File | Description |
|---|---|---|
| `ImageUploadDropzone` | `file_upload_widget.dart` | Drag-and-drop image upload zone |
| `FileUploadBar` | `file_upload_widget.dart` | "Attach files" action bar |
| `FileUploadProgressTile` | `file_upload_widget.dart` | File upload tile with progress bar |
| `FileUploadCell` | `file_upload_widget.dart` | Compact file upload cell for table rows |

### Charts & Data Viz

| Widget | File | Description |
|---|---|---|
| `MonthlyProjectionChart` | `monthly_projection_chart.dart` | Line/bar chart for monthly order projections |
| `QuarterlyCapacityChart` | `quarterly_capacity_chart.dart` | Donut + bar chart for quarterly capacity |
| `CapacitySummaryWidget` | `capacity_summary_widget.dart` | Monthly capacity summary table/chart |
| `CapacityHeatmapWidget` | `capacity_heatmap_widget.dart` | 6-month heatmap grid of capacity by line |
| `PerformanceOverviewWidget` | `performance_overview_widget.dart` | YTD performance metrics panel |
| `MonthlyStatusWidget` | `monthly_status_widget.dart` | Monthly status breakdown widget |

### Navigation & Pagination

| Widget | File | Description |
|---|---|---|
| `PaginationWidget` | `pagination_widget.dart` | Numbered page controls |
| `RowActionMenuButton` | `row_action_menu.dart` | Three-dot row-level action menu |
| `PeriodPickerWidget` | `period_picker_widget.dart` | Month/quarter period selector |
| `CustomDateSelectorPopup` | `period_picker_widget.dart` | Full custom date-range dialog |

---

## Theme System (`lib/theme/`)

### Colors — `AppColors`

> Always reference `AppColors.*` constants.
> **Never** use raw `Color(0xFF...)` values in page or widget files.

| Category | Constants |
|---|---|
| **Backgrounds** | `pageBackground`, `surface`, `border`, `tableHeaderBg`, `dropdownBg`, `uploadBarBg` |
| **Brand** | `primary` (#2084FF) |
| **Text** | `textPrimary`, `textSecondary`, `textLabel` |
| **Buttons** | `buttonPrimaryBg`, `buttonSecondaryBg`, `buttonBg` |
| **Status — Good** | `statusGoodBg`, `statusGoodText` (green) |
| **Status — Critical** | `statusCriticalBg`, `statusCriticalText` (amber) |
| **Status — At Risk** | `statusAtRiskBg`, `statusAtRiskText` (red) |
| **Status — Submitted** | `statusSubmittedBg`, `statusSubmittedText` (orange) |
| **Status — Awaiting PO** | `statusAwaitingPoBg`, `statusAwaitingPoText` (blue) |
| **Status — In Discussion** | `statusInDiscussionBg`, `statusInDiscussionText` (grey) |
| **Status — Confirmed** | `statusConfirmBg`, `statusConfirmText` (green) |
| **Status — Cancelled** | `statusCancelBg`, `statusCancelText` (red) |
| **Status — Upcoming** | `statusUpcomingBg`, `statusUpcomingText` (indigo) |
| **Status — Approved** | `statusApprovedBg`, `statusApprovedText` (teal) |
| **Status — On Time** | `statusOnTimeBg`, `statusOnTimeText` (teal) |
| **Stage badges** | `stageSewingBg/Text`, `stageCuttingBg/Text`, `stageFabricBg/Text`, `stageSamplingBg/Text` |
| **Charts** | `chartProjection`, `chartOpenCapacity`, `chartConfirmed`, `chartProjectionLight`, `chartOpenRed` |
| **Card selected** | `cardSelectedBg`, `cardSelectedBorder` |
| **Sidebar** | `sidebarActiveBlue`, `sidebarDivider`, `logoutRed` |
| **Notification** | `notificationDot` (red) |

### Typography — `AppTextStyles`

> Always reference `AppTextStyles.*` getters.
> **Never** hardcode `fontSize` or `fontWeight` in page or widget files.
> Base font: **Inter** (via `google_fonts`).

| Style | Usage |
|---|---|
| `pageTitle` | Main page h1 heading (26px, w700) |
| `sectionTitle` | Card/section titles (14px, w400) |
| `fieldLabel` | Form field labels (14px, w500) |
| `tableHeader` | Table column headers (12px, w600, grey) |
| `tableData` | Table cell content (12px, w500) |
| `tableLink` | Clickable cell values (12px, w600, blue) |
| `forecastTableCell` | Forecast table cells (12px, w500) |
| `badgeText` | Status pill text (12px, w600) |
| `statusPillText` | Small status pills (10px, w600) |
| `subText` | Supporting copy (11px, w500) |
| `breadcrumb` | Inactive breadcrumb items (13px, w400, grey) |
| `breadcrumbActive` | Active breadcrumb item (14px, w700) |
| `navItem` / `navItemActive` | Sidebar nav links (16px, w500) |
| `buttonPrimary` | Primary button label (14px, w600, white) |
| `buttonSecondary` | Secondary button label (14px, w600, dark) |
| `statCardLabel` | KPI card label (16px, w500, grey) |
| `statCardValueLarge` | KPI primary value (20px, w700) |
| `statCardValueMedium` | KPI secondary value (18px, w600) |
| `dropdownLabel` | Dropdown button label (14px, w500) |
| `searchHint` | Search placeholder (14px, w400, grey) |
| `profileName` / `profileRole` | Sidebar profile text |

---

## Icons (`assets/icons/`)

> All icons are PNG assets referenced via `Image.asset(...)` or `CircleAssetIconBadge`.
> Use `AppColors` for any icon-adjacent tint/background — never hardcode colors near icon usages.

| Asset | Used in |
|---|---|
| `texora_logo.png`, `texora_logo2.png` | Sidebar header logo |
| `dashboard.png` | Sidebar nav — Dashboard |
| `order_book.png` | Sidebar nav — Order Book |
| `order_forecast.png` | Sidebar nav — Order Forecast |
| `tna.png` | Sidebar nav — T&A |
| `capacity_board.png` | Sidebar nav — Capacity Board |
| `cost_sheet.png` | Sidebar nav — Cost Sheet |
| `buyer_list.png` | Sidebar nav — Buyer List |
| `price_approvals.png` | Sidebar nav — Price Approvals |
| `sampling.png` | Sidebar nav — Sampling |
| `line_planning_board.png` | Sidebar nav — Line Planning |
| `production_file_prepare.png` | Sidebar nav — Production File |
| `task_allocation_process.png` | Sidebar nav — Task Allocation |
| `requesation_sample.png` | Sidebar nav — Requisition Sample |
| `mat_inventory.png` | Sidebar nav — Material Inventory |
| `materials_booking.png` | Sidebar nav — Materials Booking |
| `po_management.png` | Sidebar nav — PO Management |
| `pi_management.png` | Sidebar nav — PI Management |
| `payment_manager.png` | Sidebar nav — Payment |
| `reports.png` | Sidebar nav — Reports |
| `notification.png` | Top-bar notification icon button |
| `message.png` | Top-bar chat icon button |
| `sidebar.png` | Sidebar toggle button |
| `logout.png` | Sidebar logout button |
| `created.png` | CostingActivityTimeline — Created step |
| `submitted.png` | CostingActivityTimeline — Submitted step |
| `bom.png` | CostingActivityTimeline — BOM & Feasibility step |
| `audited.png` | CostingActivityTimeline — Audited step |
| `approved.png` | CostingActivityTimeline — Approved step |
| `calender_plus.png` | FilterDropdownWidget — ship month trailing icon |
| `calander.png` | Date picker fields |
| `upload.png` | FileUploadBar |
| `xls.png` | Excel export actions |
| `download.png` | Download action buttons |
| `edit.png` | RowActionMenu — edit action |
| `delete.png` | RowActionMenu / DeleteIconButton |
| `sewing.png`, `cutting.png`, `fabric.png` | Stage badges / T&A status |
| `arrow.png`, `below_icon.png` | Directional UI indicators |
| `done.png` | Completed-state indicators |
| `image-plus.png` | ImageUploadDropzone placeholder |

---

## Key Architectural Rules

1. **No widget duplication.** Before creating any new widget, check `lib/widgets/`. If an equivalent widget already exists, extend or parameterise it — never create a second implementation of the same component.

2. **One universal table.** All tabular data — Order Book, Cost Sheet, Order Forecast, T&A — must be rendered using widgets exported from `universal_table_widget.dart`. Do **not** create standalone table widgets in any other file.

3. **Theme-only colors & text.** All `Color` values must come from `AppColors`. All `TextStyle` values must come from `AppTextStyles`. Raw literals (`Color(0xFF...)`, `fontSize: 14`, `fontWeight: FontWeight.w600`) in widget or page files are not permitted.

4. **Asset-only icons for nav & status badges.** Sidebar and status-badge icons use PNG assets from `assets/icons/`. Material `Icons.*` may only be used for generic UI affordances (sort arrows, close `×` buttons, etc.) where no custom asset exists.

5. **`PageLayout` wraps every page.** Every route-level page widget must return `PageLayout(...)` as its root, ensuring consistent top-bar, sidebar, and scrollable content behaviour across all screens.

6. **Mock data stays in `lib/data/`.** No inline hard-coded lists in pages or widgets. All sample/stub data lives in the `data/mock_*.dart` files.

7. **`AppStateProvider` for cross-page state.** Anything that needs to persist or be shared across pages goes through `AppStateProvider` (Provider package). Widgets manage only their own local ephemeral state with `setState`.
