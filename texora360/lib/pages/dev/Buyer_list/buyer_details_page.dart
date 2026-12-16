import 'package:file_saver/file_saver.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:texora360/model/buyer/buyer.dart';
import 'package:texora360/pages/dev/Buyer_list/buyer_nomination_changes_section.dart';
import 'package:texora360/services/fetchapi.dart';
import 'package:texora360/theme/app_colors.dart';
import 'package:texora360/theme/app_text_styles.dart';

import 'package:texora360/widgets/breadcrumb.dart';
import 'package:texora360/widgets/buttons.dart';
import 'package:texora360/widgets/icon_widgets.dart';
import 'package:texora360/widgets/input_form_fields.dart' show LabeledDateField;
import 'package:texora360/widgets/page_layout.dart';
import 'package:texora360/widgets/selecting_and_copying_text.dart';
import 'package:texora360/widgets/universal_table_widget.dart';
import 'package:texora360/utility/responsive.dart';

/// The buyer detail screen. Every displayed value comes from GET /buyers/:id.
class BuyerDetailsPage extends StatefulWidget {
  final int buyerId;

  const BuyerDetailsPage({super.key, required this.buyerId});

  @override
  State<BuyerDetailsPage> createState() => _BuyerDetailsPageState();
}

class _BuyerDetailsPageState extends State<BuyerDetailsPage> {
  final _fetchApi = FetchApi();
  Buyer? _buyer;
  bool _isLoading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _fetchApi.close();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final buyer = await _fetchApi.fetchBuyer(widget.buyerId);
      if (!mounted) return;
      setState(() {
        _buyer = buyer;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = '$e';
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const PageLayout(
        content: Center(child: CircularProgressIndicator()),
      );
    }
    if (_error != null || _buyer == null) {
      return PageLayout(
        content: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SelectableOverflowText(
                'Failed to load buyer',
                style: AppTextStyles.pageTitle,
              ),
              const SizedBox(height: 8),
              SelectableOverflowText(
                _error ?? 'Buyer not found',
                style: AppTextStyles.tableData.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 16),
              SecondaryButton(label: 'Retry', onPressed: _load),
            ],
          ),
        ),
      );
    }

    return _BuyerDetailsView(buyer: _buyer!);
  }
}

class _BuyerDetailsView extends StatelessWidget {
  final Buyer buyer;

  const _BuyerDetailsView({required this.buyer});

  @override
  Widget build(BuildContext context) {
    return PageLayout(
      content: SafeArea(
        child: Padding(
          padding: Responsive.pagePadding(context),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const _TopBar(),
              const SizedBox(height: 20),
              Expanded(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _BuyerSummaryCard(buyer: buyer),
                      SizedBox(height: _sz(context, 12, 16)),
                      _ResponsiveTwoColumn(
                        leftFlex: 2,
                        rightFlex: 1,
                        rowHeight: _sz(context, 300, 380),
                        left: _BuyerInformationCard(buyer: buyer),
                        right: _DocumentManagementCard(
                          documents: buyer.documents,
                        ),
                      ),
                      SizedBox(height: _sz(context, 12, 16)),
                      SizedBox(
                        width: double.infinity,
                        child: _DataSection(
                          iconAsset: 'assets/icons/bi.png',
                          title: 'Business Information',
                          showHeaderDivider: false,
                          child: Column(
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(8),
                                child: _BusinessInfoTable(
                                  rows: buyer.businessInfo,
                                ),
                              ),
                              const SizedBox(height: 8),
                            ],
                          ),
                        ),
                      ),

                      SizedBox(height: _sz(context, 12, 16)),
                      _ResponsiveTwoColumn(
                        leftFlex: 1,
                        rightFlex: 1,
                        rowHeight: _sz(context, 312, 395),
                        left: _BankInformationCard(rows: buyer.bankInfo),
                        right: _PaymentTermsCard(settings: buyer.settings),
                      ),
                      SizedBox(height: _sz(context, 12, 16)),
                      _DataSection(
                        icon: Icons.local_shipping_outlined,
                        title: 'Shipping Destination',
                        showHeaderDivider: false,
                        child: _DetailsTable(
                          columns: const [
                            ForecastTableColumn(
                              label: '#',
                              flex: 6,
                              minWidth: 60,
                            ),
                            ForecastTableColumn(
                              label: 'Destination Country',
                              flex: 19,
                              minWidth: 190,
                            ),
                            ForecastTableColumn(
                              label: 'Address',
                              flex: 36,
                              minWidth: 360,
                            ),
                            ForecastTableColumn(
                              label: 'Port (Origin)',
                              flex: 16,
                              minWidth: 160,
                            ),
                            ForecastTableColumn(
                              label: 'Port (Destination)',
                              flex: 17,
                              minWidth: 170,
                            ),
                          ],
                          rows: [
                            for (
                              var i = 0;
                              i < buyer.shippingDestinations.length;
                              i++
                            )
                              [
                                '${i + 1}',
                                _formatCountry(
                                  buyer
                                      .shippingDestinations[i]
                                      .destinationCountry,
                                ),
                                _orDash(buyer.shippingDestinations[i].address),
                                _orDash(
                                  buyer.shippingDestinations[i].portOrigin,
                                ),
                                _orDash(
                                  buyer.shippingDestinations[i].portDestination,
                                ),
                              ],
                          ],
                        ),
                      ),
                      SizedBox(height: _sz(context, 12, 16)),
                      _CommercialConfigurationCard(settings: buyer.settings),
                      SizedBox(height: _sz(context, 12, 16)),
                      _ResponsiveTwoColumn(
                        leftFlex: 7,
                        rightFlex: 3,
                        left: _BusinessCommissionCard(settings: buyer.settings),
                        right: _QualityConfigurationCard(
                          settings: buyer.settings,
                        ),
                      ),
                      SizedBox(height: _sz(context, 12, 16)),
                      _DataSection(
                        icon: Icons.assignment_outlined,
                        title: 'Sample Details',
                        showHeaderDivider: false,
                        child: _DetailsTable(
                          columns: const [
                            ForecastTableColumn(
                              label: '#',
                              flex: 6,
                              minWidth: 60,
                            ),
                            ForecastTableColumn(
                              label: 'Sample Type',
                              flex: 26,
                              minWidth: 260,
                            ),
                            ForecastTableColumn(
                              label: 'Total Qty',
                              flex: 22,
                              minWidth: 220,
                            ),
                          ],
                          rows: [
                            for (var i = 0; i < buyer.sampleDetails.length; i++)
                              [
                                '${i + 1}',
                                _orDash(buyer.sampleDetails[i].sampleType),
                                '${buyer.sampleDetails[i].totalQty}',
                              ],
                          ],
                        ),
                      ),
                      SizedBox(height: _sz(context, 12, 16)),
                      _DataSection(
                        icon: Icons.receipt_long_outlined,
                        title: 'Audit & Compliance list',

                        child: _DetailsTable(
                          columns: const [
                            ForecastTableColumn(
                              label: '#',
                              flex: 6,
                              minWidth: 60,
                            ),
                            ForecastTableColumn(
                              label: 'Audit Name',
                              flex: 18,
                              minWidth: 180,
                            ),
                            ForecastTableColumn(
                              label: 'Expiry Date',
                              flex: 18,
                              minWidth: 180,
                            ),
                            ForecastTableColumn(
                              label: 'Annual Cost',
                              flex: 18,
                              minWidth: 180,
                            ),
                          ],
                          rows: [
                            for (
                              var i = 0;
                              i < buyer.auditCompliance.length;
                              i++
                            )
                              [
                                '${i + 1}',
                                _orDash(buyer.auditCompliance[i].auditName),
                                _formatDate(
                                  buyer.auditCompliance[i].expiryDate,
                                ),
                                _formatAmount(
                                  buyer.auditCompliance[i].annualCost,
                                ),
                              ],
                          ],
                        ),
                      ),
                      SizedBox(height: _sz(context, 12, 16)),
                      _VendorInformationCard(settings: buyer.settings),
                      SizedBox(height: _sz(context, 12, 16)),
                      _DataSection(
                        icon: Icons.inventory_2_outlined,
                        title: 'Size List',
                        showHeaderDivider: false,
                        child: _DetailsTable(
                          columns: const [
                            ForecastTableColumn(
                              label: '#',
                              flex: 6,
                              minWidth: 60,
                            ),
                            ForecastTableColumn(
                              label: 'Department',
                              flex: 16,
                              minWidth: 160,
                            ),
                            ForecastTableColumn(
                              label: 'Product Category',
                              flex: 17,
                              minWidth: 170,
                            ),
                            ForecastTableColumn(
                              label: 'Product Type',
                              flex: 19,
                              minWidth: 190,
                            ),
                            ForecastTableColumn(
                              label: 'Size Type',
                              flex: 15,
                              minWidth: 150,
                            ),
                          ],
                          rows: [
                            for (var i = 0; i < buyer.sizeList.length; i++)
                              [
                                '${i + 1}',
                                _orDash(buyer.sizeList[i].department),
                                _orDash(buyer.sizeList[i].productCategory),
                                _orDash(buyer.sizeList[i].productType),
                                _orDash(buyer.sizeList[i].sizeType),
                              ],
                          ],
                        ),
                      ),
                      SizedBox(height: _sz(context, 12, 16)),
                      _DataSection(
                        icon: Icons.article_outlined,
                        title: 'Materials List',
                        showHeaderDivider: false,
                        child: _MaterialsTable(rows: buyer.materials),
                      ),
                      SizedBox(height: _sz(context, 12, 16)),
                      // #1918: nominated items changes, and the bids / PIs
                      // they flagged for review.
                      _DataSection(
                        icon: Icons.history,
                        title: 'Nominated items: changes & review',
                        showHeaderDivider: false,
                        child: BuyerNominationChangesSection(
                          buyerId: buyer.id,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar();

  @override
  Widget build(BuildContext context) {
    // HeaderTitle's look (laptop 16px, else the breakpoint's page title),
    // drawn with SelectableOverflowText so the title can be copied.
    final isLaptop = Responsive.isLaptop(context);
    final pageTitle = Responsive.pageTitleStyle(context);
    final titleColumn = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        SelectableOverflowText(
          'Buyer Details',
          style: AppTextStyles.pageTitle.copyWith(
            fontSize: isLaptop ? 16 : pageTitle.fontSize,
            fontWeight: isLaptop ? FontWeight.w600 : pageTitle.fontWeight,
          ),
        ),
        const SizedBox(height: 4),
        const Breadcrumb(
          crumbs: ['Dashboard', 'Buyer List', 'Buyer Details'],
          routes: ['/dev/dashboard', '/dev/buyer-list', null],
        ),
      ],
    );

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: titleColumn),
        const SizedBox(width: 10),
        const NotificationIconButton(),
        const SizedBox(width: 8),
        const ChatIconButton(),
      ],
    );
  }
}

class _BuyerSummaryCard extends StatelessWidget {
  final Buyer buyer;

  const _BuyerSummaryCard({required this.buyer});

  @override
  Widget build(BuildContext context) {
    return _Card(
      padding: EdgeInsets.all(_sz(context, 12, 16)),
      child: LayoutBuilder(
        builder: (context, constraints) {
          // A real desktop/laptop browser window is very often narrower
          // than the 1440px "desktop" device-type cutoff (e.g. 1280–1366px
          // screens), so this uses the card's own available width — same
          // as the original design — rather than Responsive.getDeviceType,
          // to decide between the row layout and the stacked one.
          final isWide = constraints.maxWidth >= 1000;

          final identity = _SummaryIdentity(buyer: buyer, compact: !isWide);
          final contact = _SummaryContact(buyer: buyer, compact: !isWide);
          final address = _SummaryAddress(buyer: buyer, compact: !isWide);

          if (isWide) {
            return ConstrainedBox(
              constraints: BoxConstraints(minHeight: _sz(context, 130, 162)),
              child: IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(flex: 3, child: identity),
                    const _VerticalDivider(),
                    Expanded(flex: 2, child: contact),
                    const _VerticalDivider(),
                    Expanded(flex: 4, child: address),
                  ],
                ),
              ),
            );
          }

          // Two columns: identity on its own, and contact + address
          // stacked as two rows inside the second column. Sized to its own
          // content (no forced height) so there's no leftover blank space.
          return IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(flex: 5, child: identity),
                const _VerticalDivider(),
                Expanded(
                  flex: 4,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      contact,
                      SizedBox(height: _sz(context, 12, 16)),
                      address,
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _SummaryIdentity extends StatelessWidget {
  final Buyer buyer;
  final bool compact;

  const _SummaryIdentity({required this.buyer, required this.compact});

  @override
  Widget build(BuildContext context) {
    final createdAt = buyer.meta.createdAt;
    final isMobile = Responsive.isMobile(context);
    final imageSize = isMobile ? 100.0 : _sz(context, 104, 130);
    final gap = isMobile ? 16.0 : _sz(context, 24, 40);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Container(
          width: imageSize,
          height: imageSize,
          decoration: BoxDecoration(
            color: AppColors.inputSectionBg,
            borderRadius: BorderRadius.circular(8),
          ),
          clipBehavior: Clip.antiAlias,
          child: buyer.buyerPictureUrl.isEmpty
              ? Icon(
                  Icons.business_outlined,
                  size: imageSize * 0.48,
                  color: AppColors.textSecondary,
                )
              : Image.network(
                  buyer.buyerPictureUrl,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => Icon(
                    Icons.business_outlined,
                    size: imageSize * 0.48,
                    color: AppColors.textSecondary,
                  ),
                ),
        ),
        SizedBox(width: gap),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Flexible(
                    child: SelectableOverflowText(
                      buyer.buyerName.isEmpty
                          ? 'Unnamed buyer'
                          : buyer.buyerName,
                      style: AppTextStyles.pageTitle.copyWith(
                        fontSize: _sz(context, 20, 24),
                        height: 1,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  const _StatusBadge(label: 'Active'),
                ],
              ),

              SizedBox(height: _sz(context, 12, 16)),

              _CopyText(label: 'Buyer ID:', value: 'BU-${buyer.id}'),

              SizedBox(height: _sz(context, 12, 16)),

              _FieldSelection(
                child: Row(
                  children: [
                    SelectableOverflowText(
                      'Onboard Date: ',
                      style: _labelStyle(context).copyWith(height: 1),
                    ),
                    Flexible(
                      child: SelectableOverflowText(
                        createdAt == null
                            ? '—'
                            : LabeledDateField.format(createdAt),
                        style: _valueStyle(context).copyWith(height: 1),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SummaryContact extends StatelessWidget {
  final Buyer buyer;
  final bool compact;

  const _SummaryContact({required this.buyer, required this.compact});

  @override
  Widget build(BuildContext context) {
    final horizontalPadding = Responsive.isMobile(context)
        ? 0.0
        : _sz(context, 20, 28);
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _IconText(
            icon: Icons.mail_outline,
            text: buyer.email.isEmpty ? '—' : buyer.email,
          ),
          SizedBox(height: _sz(context, 12, 18)),
          _IconText(
            icon: Icons.phone_outlined,
            text: buyer.phoneNumber.isEmpty
                ? '—'
                : _formatPhoneNumber(buyer.phoneNumber, buyer.country),
          ),
          SizedBox(height: _sz(context, 12, 18)),
          _IconText(
            icon: Icons.language_outlined,
            text: buyer.website.isEmpty ? '—' : buyer.website,
          ),
        ],
      ),
    );
  }
}

class _SummaryAddress extends StatelessWidget {
  final Buyer buyer;
  final bool compact;

  const _SummaryAddress({required this.buyer, required this.compact});

  @override
  Widget build(BuildContext context) {
    // Only match _SummaryContact's horizontal padding in the compact
    // (stacked) layout, where the two sit in the same column and need to
    // line up. In the wide 3-column desktop layout, Address has its own
    // column separated by a divider, so it keeps its original flush
    // padding (top only).
    final horizontalPadding = compact && !Responsive.isMobile(context)
        ? 0.0
        : _sz(context, 20, 28);
    return Padding(
      padding: EdgeInsets.only(
        top: _sz(context, 20, 28),
        left: horizontalPadding,
        right: horizontalPadding,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 20,
            height: 20,
            child: Icon(
              Icons.location_on_outlined,
              size: _sz(context, 16, 20),
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: SelectableOverflowText(
              buyer.hqAddress.isEmpty ? '—' : buyer.hqAddress,
              style: _valueStyle(context).copyWith(
                fontSize: _sz(context, 14, 18),
                fontWeight: FontWeight.w600,
                height: 1.2,
                letterSpacing: 0,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BuyerInformationCard extends StatelessWidget {
  final Buyer buyer;

  const _BuyerInformationCard({required this.buyer});

  String _orDash(String value) => value.isEmpty ? '—' : value;

  @override
  Widget build(BuildContext context) {
    return _DataSection(
      iconAsset: 'assets/icons/buyer.png',
      title: 'Buyer Information',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: _InfoGrid(
              items: [
                _InfoItem('Contact Person:', _orDash(buyer.contactPersonName)),
                _InfoItem('Email:', _orDash(buyer.email)),
                _InfoItem('Phone:', _orDash(buyer.phoneNumber)),
                _InfoItem('Website:', _orDash(buyer.website)),
              ],
            ),
          ),

          Container(height: 1, color: AppColors.border),

          Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: _InfoGrid(
              items: [
                _InfoItem('Buyer Group:', _orDash(buyer.buyerGroup)),
                _InfoItem('Brand:', _orDash(buyer.brand)),
                _InfoItem(
                  'Country:',
                  '',
                  customValue: _CountryValue(country: buyer.country),
                ),
                _InfoItem('Region:', _orDash(buyer.region)),
              ],
            ),
          ),

          Container(height: 1, color: AppColors.border),

          Padding(
            padding: EdgeInsets.all(_sz(context, 12, 16)),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final address = _InfoItem(
                  'Headquarters Address:',
                  _orDash(buyer.hqAddress),
                );
                final certificates = _FieldSelection(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SelectableOverflowText(
                        'Buyer certificate required:',
                        style: _labelStyle(context),
                      ),
                      const SizedBox(height: 4),
                      if (buyer.requiredCertificates.isEmpty)
                        SelectableOverflowText(
                          'None specified',
                          style: _valueStyle(context),
                        )
                      else
                        Wrap(
                          spacing: 10,
                          runSpacing: 8,
                          children: [
                            for (final cert in buyer.requiredCertificates)
                              _CertificateChip(label: cert),
                          ],
                        ),
                    ],
                  ),
                );

                if (constraints.maxWidth < 560) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      address,
                      const SizedBox(height: 20),
                      certificates,
                    ],
                  );
                }

                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: address),
                    const SizedBox(width: 24),
                    Expanded(child: certificates),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _DocumentManagementCard extends StatelessWidget {
  final BuyerDocuments documents;

  const _DocumentManagementCard({required this.documents});

  @override
  Widget build(BuildContext context) {
    return _DataSection(
      icon: Icons.file_copy_outlined,
      title: 'Document Management',
      // Sized by its rows (no fixed height, which overflowed on laptop);
      // _ResponsiveTwoColumn stretches it to the Buyer Information card.
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: _sz(context, 12, 16),
          vertical: 8,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final slot in BuyerDocumentSlot.values) ...[
              _DocumentRow(label: slot.label, url: documents.urlFor(slot)),
              if (slot != BuyerDocumentSlot.values.last)
                const SizedBox(height: 8),
            ],
          ],
        ),
      ),
    );
  }
}

class _BankInformationCard extends StatefulWidget {
  final List<BuyerBankInfo> rows;

  const _BankInformationCard({required this.rows});

  @override
  State<_BankInformationCard> createState() => _BankInformationCardState();
}

class _BankInformationCardState extends State<_BankInformationCard> {
  int _selectedIndex = 0;

  @override
  void didUpdateWidget(covariant _BankInformationCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_selectedIndex >= widget.rows.length) {
      _selectedIndex = widget.rows.isEmpty ? 0 : widget.rows.length - 1;
    }
  }

  @override
  Widget build(BuildContext context) {
    final bank = widget.rows.isEmpty
        ? const BuyerBankInfo()
        : widget.rows[_selectedIndex];

    return _DataSection(
      iconAsset: 'assets/icons/bank.png',
      title: 'Bank Information',
      trailing: widget.rows.isEmpty
          ? null
          : _BankTabs(
              count: widget.rows.length,
              selectedIndex: _selectedIndex,
              onSelected: (index) => setState(() => _selectedIndex = index),
            ),
      child: _KeyValueList(
        rows: [
          ('Bank Name:', _orDash(bank.bankName), null),
          ('Branch Name:', _orDash(bank.branchName), null),
          ('Account Name:', _orDash(bank.accountHolderName), null),
          ('Account Number:', _orDash(bank.accountNumber), null),
          ('SWIFT Code:', _orDash(bank.swiftCode), null),
          (
            'Currency:',
            _formatCurrency(bank.currency),
            _currencyFlag(bank.currency),
          ),
        ],
      ),
    );
  }
}

class _BankTabs extends StatelessWidget {
  final int count;
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  const _BankTabs({
    required this.count,
    required this.selectedIndex,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 280),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (var i = 0; i < count; i++) ...[
              _BankTab(
                label: 'Bank ${i + 1}',
                selected: i == selectedIndex,
                onTap: () => onSelected(i),
              ),
              if (i != count - 1) const SizedBox(width: 4),
            ],
          ],
        ),
      ),
    );
  }
}

class _BankTab extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _BankTab({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? AppColors.primary : AppColors.buttonSecondaryBg,
      borderRadius: BorderRadius.circular(2),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(2),
        child: Container(
          height: _sz(context, 20, 24),
          constraints: const BoxConstraints(minWidth: 48),
          padding: const EdgeInsets.symmetric(horizontal: 10),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            border: Border.all(
              color: selected ? AppColors.primary : AppColors.border,
            ),
            borderRadius: BorderRadius.circular(2),
          ),
          child: Text(
            label,
            style: AppTextStyles.badgeText.copyWith(
              fontSize: 10,
              color: selected ? Colors.white : AppColors.textPrimary,
            ),
          ),
        ),
      ),
    );
  }
}

class _PaymentTermsCard extends StatelessWidget {
  final BuyerSettings settings;

  const _PaymentTermsCard({required this.settings});

  @override
  Widget build(BuildContext context) {
    return _DataSection(
      iconAsset: 'assets/icons/pay.png',
      title: 'Payment Terms',
      child: _KeyValueList(
        rows: [
          ('Payment System:', _orDash(settings.paymentSystem), null),
          ('Credit Terms:', _orDash(settings.creditTerms), null),
          (
            'Currency:',
            _formatCurrency(settings.currency),
            _currencyFlag(settings.currency),
          ),
        ],
      ),
    );
  }
}

class _CommercialConfigurationCard extends StatelessWidget {
  final BuyerSettings settings;

  const _CommercialConfigurationCard({required this.settings});

  @override
  Widget build(BuildContext context) {
    return _DataSection(
      icon: Icons.person_outline,
      title: 'Commercial Configuration',
      child: _InfoGrid(
        items: [
          _InfoItem(
            'Insurance Checked By:',
            _orDash(settings.insuranceCheckedBy),
          ),
          _InfoItem('Insurance Limit:', _formatAmount(settings.insuranceLimit)),
          _InfoItem(
            'Currency:',
            _formatCurrency(settings.commercialCurrency),
            leading: _currencyFlag(settings.commercialCurrency),
          ),
          _InfoItem('Effective Date:', _formatDate(settings.effectiveDate)),
          _InfoItem('Expiry Date:', _formatDate(settings.expiryDate)),
          _InfoItem('Credit Days:', '${settings.creditDays}'),
          _InfoItem(
            'Approval Document:',
            '',
            customValue: _DocumentRow(
              label: 'Approval Document',
              url: settings.approvalDocumentUrl,
              showLabel: false,
            ),
          ),
          _InfoItem('Payment Terms:', _orDash(settings.paymentTermsOption)),
        ],
      ),
    );
  }
}

class _BusinessCommissionCard extends StatelessWidget {
  final BuyerSettings settings;

  const _BusinessCommissionCard({required this.settings});

  @override
  Widget build(BuildContext context) {
    return _DataSection(
      icon: Icons.handshake_outlined,
      title: 'Business Commission %',
      child: _MetricGrid(
        metrics: [
          ('Commission %', '${settings.commissionPercent}%'),
          ('Buying House', _orDash(settings.buyingHouse)),
          ('Export House', _orDash(settings.exportHouse)),
          ('Buying / Sourcing', _orDash(settings.buyingSourcing)),
          ('FOB Value', _formatAmount(settings.fobValue)),
        ],
      ),
    );
  }
}

class _QualityConfigurationCard extends StatelessWidget {
  final BuyerSettings settings;

  const _QualityConfigurationCard({required this.settings});

  @override
  Widget build(BuildContext context) {
    return _DataSection(
      icon: Icons.handshake_outlined,
      title: 'Quality Configuration',
      child: _MetricGrid(
        metrics: [
          ('Inspection Level', _orDash(settings.inspectionLevel)),
          ('Inspection Authority', _orDash(settings.inspectionAuthority)),
          ('Season', _orDash(settings.seasonality)),
        ],
      ),
    );
  }
}

class _VendorInformationCard extends StatelessWidget {
  final BuyerSettings settings;

  const _VendorInformationCard({required this.settings});

  @override
  Widget build(BuildContext context) {
    return _DataSection(
      icon: Icons.delivery_dining_outlined,
      title: 'Vendor Information',
      child: _MetricGrid(
        metrics: [
          ('Vendor ID', _orDash(settings.vendorCode)),
          ('Expiry Date', _formatDate(settings.vendorExpiryDate)),
          ('Annual Cost', _formatAmount(settings.vendorAnnualCost)),
        ],
      ),
    );
  }
}

class _MaterialsTable extends StatelessWidget {
  final List<BuyerMaterial> rows;

  const _MaterialsTable({required this.rows});

  @override
  Widget build(BuildContext context) {
    final isLaptop = Responsive.isLaptop(context);
    return ForecastTableWidget(
      dataRowHeight: _tableRowHeight(isLaptop),
      dataCellPadding: _tableCellPadding(isLaptop),
      columns: _scaledColumns(const [
        ForecastTableColumn(label: '#', flex: 6, minWidth: 60),
        ForecastTableColumn(label: 'Department', flex: 15, minWidth: 150),
        ForecastTableColumn(label: 'Item Category', flex: 16, minWidth: 160),
        ForecastTableColumn(label: 'Sub Category', flex: 15, minWidth: 150),
        ForecastTableColumn(label: 'Item Name', flex: 16, minWidth: 160),
        ForecastTableColumn(label: 'Certificate Name', flex: 17, minWidth: 170),
        ForecastTableColumn(
          label: 'Test Requirement Name',
          flex: 18,
          minWidth: 180,
        ),
        ForecastTableColumn(
          label: 'Nominated Supplier',
          flex: 18,
          minWidth: 180,
        ),
      ], isLaptop),
      rows: [
        for (var i = 0; i < rows.length; i++)
          [
            _TableText('${i + 1}'),
            _TableText(_orDash(rows[i].department)),
            _TableText(_orDash(rows[i].itemCategory)),
            _TableText(_orDash(rows[i].subCategory)),
            _TableText(_orDash(rows[i].materialName)),
            _TableText(
              _orDash(
                rows[i].certificateOverrides.isEmpty
                    ? ''
                    : rows[i].certificateOverrides.first,
              ),
            ),
            _TableText(
              _orDash(
                rows[i].testRequirementOverrides.isEmpty
                    ? ''
                    : rows[i].testRequirementOverrides.first,
              ),
            ),
            _TableText(_orDash(rows[i].supplierName)),
          ],
      ],
    );
  }
}

/// Renders [Buyer.businessInfo] as the "Business Information" table —
/// Empty when the buyer has no business-info rows (add_buyer_page.dart
/// only submits a row once at least one of its fields is filled in — see
/// AddBuyerPage._buildBuyer).
class _BusinessInfoTable extends StatelessWidget {
  final List<BuyerBusinessInfo> rows;

  const _BusinessInfoTable({required this.rows});

  @override
  Widget build(BuildContext context) {
    return _DetailsTable(
      columns: const [
        ForecastTableColumn(label: '#', flex: 6, minWidth: 60),
        ForecastTableColumn(
          label: 'Business Category',
          flex: 18,
          minWidth: 180,
        ),
        ForecastTableColumn(label: 'Product Category', flex: 17, minWidth: 170),
        ForecastTableColumn(
          label: 'Annual Business Turnover',
          flex: 19,
          minWidth: 190,
        ),
        ForecastTableColumn(
          label: 'Annual Order Quantity',
          flex: 19,
          minWidth: 190,
        ),
      ],
      rows: [
        for (var i = 0; i < rows.length; i++)
          [
            '${i + 1}',
            rows[i].businessCategory.isEmpty ? '—' : rows[i].businessCategory,
            rows[i].productCategory.isEmpty ? '—' : rows[i].productCategory,
            rows[i].annualBusinessTurnover.isEmpty
                ? '—'
                : rows[i].annualBusinessTurnover,
            rows[i].annualOrderQuantity.isEmpty
                ? '—'
                : rows[i].annualOrderQuantity,
          ],
      ],
    );
  }
}

class _DetailsTable extends StatelessWidget {
  final List<ForecastTableColumn> columns;
  final List<List<String>> rows;
  final List<Color?>? rowBackgrounds;
  final Color? borderColor;

  const _DetailsTable({
    required this.columns,
    required this.rows,
    this.rowBackgrounds,
    this.borderColor,
  });

  @override
  Widget build(BuildContext context) {
    final isLaptop = Responsive.isLaptop(context);
    return ForecastTableWidget(
      columns: _scaledColumns(columns, isLaptop),
      dataRowHeight: _tableRowHeight(isLaptop),
      dataCellPadding: _tableCellPadding(isLaptop),
      rowBackgrounds: rowBackgrounds,
      borderColor: borderColor ?? AppColors.border,
      rows: [
        for (final row in rows) [for (final cell in row) _TableText(cell)],
      ],
    );
  }
}

class _DataSection extends StatelessWidget {
  final IconData? icon;
  final String? iconAsset;
  final String title;
  final Widget child;
  final Widget? trailing;
  final bool showHeaderDivider;
  final EdgeInsetsGeometry padding;

  const _DataSection({
    this.icon,
    this.iconAsset,
    required this.title,
    required this.child,
    this.trailing,
    this.showHeaderDivider = true,
    this.padding = const EdgeInsets.all(16),
  }) : assert(icon != null || iconAsset != null);

  @override
  Widget build(BuildContext context) {
    return _Card(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            constraints: BoxConstraints(minHeight: _sz(context, 46, 58)),
            padding: EdgeInsets.symmetric(
              horizontal: _sz(context, 12, 16),
              vertical: _sz(context, 8, 12),
            ),
            decoration: BoxDecoration(
              border: showHeaderDivider
                  ? const Border(bottom: BorderSide(color: AppColors.border))
                  : null,
            ),
            child: Row(
              children: [
                _SectionIcon(icon: icon, asset: iconAsset),
                const SizedBox(width: 12),
                Expanded(
                  child: SelectableOverflowText(
                    title,
                    style: AppTextStyles.pageTitle.copyWith(
                      fontSize: _sz(context, 14, 18),
                    ),
                  ),
                ),
                ?trailing,
              ],
            ),
          ),
          Padding(
            padding: EdgeInsets.symmetric(vertical: _sz(context, 12, 16)),
            child: child,
          ),
        ],
      ),
    );
  }
}

class _ResponsiveTwoColumn extends StatefulWidget {
  final int leftFlex;
  final int rightFlex;
  final Widget left;
  final Widget right;
  final double? rowHeight;

  const _ResponsiveTwoColumn({
    required this.leftFlex,
    required this.rightFlex,
    required this.left,
    required this.right,
    this.rowHeight,
  });

  @override
  State<_ResponsiveTwoColumn> createState() => _ResponsiveTwoColumnState();
}

/// Side by side, both cards take the taller card's height. Each _Card
/// reports its natural height (see [_CardHeightReport]); IntrinsicHeight
/// can't be used because the cards contain LayoutBuilders.
class _ResponsiveTwoColumnState extends State<_ResponsiveTwoColumn> {
  double _leftHeight = 0;
  double _rightHeight = 0;

  void _report(bool left, double height) {
    final current = left ? _leftHeight : _rightHeight;
    if ((current - height).abs() < 0.5) return;
    // Reported during layout: apply it on the next frame.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      setState(() => left ? _leftHeight = height : _rightHeight = height);
    });
  }

  @override
  Widget build(BuildContext context) {
    final leftFlex = widget.leftFlex;
    final rightFlex = widget.rightFlex;
    final left = widget.left;
    final right = widget.right;
    final rowHeight = widget.rowHeight;
    return LayoutBuilder(
      builder: (context, constraints) {
        // Uses the container's own width (like the original design) rather
        // than Responsive.getDeviceType, since a real desktop/laptop
        // browser window is very often narrower than the 1440px "desktop"
        // device-type cutoff (e.g. 1280–1366px screens) and still needs the
        // side-by-side row layout.
        if (constraints.maxWidth < 1000) {
          return Column(
            children: [
              left,
              SizedBox(height: _sz(context, 12, 16)),
              right,
            ],
          );
        }

        // A configured row height is a baseline, not a hard cap: both cards
        // grow to the taller one's natural height, so neither overflows.
        final minHeight = [
          rowHeight ?? 0.0,
          _leftHeight,
          _rightHeight,
        ].reduce((a, b) => a > b ? a : b);
        Widget constrain(Widget child, bool isLeft) => _CardHeightReport(
          onHeight: (h) => _report(isLeft, h),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: minHeight),
            child: child,
          ),
        );

        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(flex: leftFlex, child: constrain(left, true)),
            SizedBox(width: _sz(context, 12, 16)),
            Expanded(flex: rightFlex, child: constrain(right, false)),
          ],
        );
      },
    );
  }
}

class _Card extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;

  const _Card({required this.child, this.padding = const EdgeInsets.all(16)});

  @override
  Widget build(BuildContext context) {
    final report = _CardHeightReport.maybeOf(context);
    return Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: const Color(0xFFFFFFFF),
        borderRadius: BorderRadius.circular(8),
        boxShadow: const [
          BoxShadow(
            color: Color(0x14000000),
            offset: Offset(0, 1),
            blurRadius: 4,
          ),
        ],
      ),
      // In a _ResponsiveTwoColumn row the card may be stretched past its
      // content; the Align keeps the content at its natural height so that
      // height (plus padding) can be reported.
      child: report == null
          ? child
          : Align(
              alignment: Alignment.topCenter,
              heightFactor: 1,
              child: _SizeReporter(
                onHeight: (h) => report(h + padding.vertical),
                child: child,
              ),
            ),
    );
  }
}

/// Lets a _ResponsiveTwoColumn row hear the natural height of the _Card
/// below it.
class _CardHeightReport extends InheritedWidget {
  final ValueChanged<double> onHeight;

  const _CardHeightReport({required this.onHeight, required super.child});

  static ValueChanged<double>? maybeOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<_CardHeightReport>()?.onHeight;

  @override
  bool updateShouldNotify(_CardHeightReport oldWidget) => false;
}

class _SizeReporter extends SingleChildRenderObjectWidget {
  final ValueChanged<double> onHeight;

  const _SizeReporter({required this.onHeight, super.child});

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderSizeReporter(onHeight);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderSizeReporter renderObject,
  ) {
    renderObject.onHeight = onHeight;
  }
}

class _RenderSizeReporter extends RenderProxyBox {
  ValueChanged<double> onHeight;

  _RenderSizeReporter(this.onHeight);

  @override
  void performLayout() {
    super.performLayout();
    onHeight(size.height);
  }
}

class _InfoGrid extends StatelessWidget {
  final List<_InfoItem> items;

  const _InfoGrid({required this.items});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        _buildGrid(context, items.take(4).toList()),
        if (items.length > 4)
          Container(
            margin: EdgeInsets.only(top: _sz(context, 16, 20)),
            height: 1,
            color: AppColors.border,
          ),
        if (items.length > 4)
          Padding(
            padding: EdgeInsets.only(top: _sz(context, 16, 20)),
            child: _buildGrid(context, items.skip(4).toList()),
          ),
      ],
    );
  }

  Widget _buildGrid(BuildContext context, List<_InfoItem> gridItems) {
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: _sz(context, 12, 16)),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final columns = constraints.maxWidth < 560
              ? 1
              : constraints.maxWidth < 900
              ? 2
              : 4;

          final spacing = _sz(context, 12, 16);

          final itemWidth =
              (constraints.maxWidth - spacing * (columns - 1)) / columns;

          return Wrap(
            spacing: spacing,
            runSpacing: _sz(context, 16, 20),
            children: [
              for (final item in gridItems)
                SizedBox(width: itemWidth, child: item),
            ],
          );
        },
      ),
    );
  }
}

class _InfoItem extends StatelessWidget {
  final String label;
  final String value;
  final Widget? leading;
  final Widget? customValue;

  const _InfoItem(this.label, this.value, {this.leading, this.customValue});

  @override
  Widget build(BuildContext context) {
    return _FieldSelection(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SelectableOverflowText(label, style: _labelStyle(context)),
          const SizedBox(height: 4),
          if (customValue != null)
            customValue!
          else
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (leading != null) ...[
                  Padding(
                    padding: const EdgeInsets.only(top: 1),
                    child: leading!,
                  ),
                  const SizedBox(width: 6),
                ],
                Expanded(
                  child: SelectableOverflowText(
                    value,
                    style: _valueStyle(context),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

class _KeyValueList extends StatelessWidget {
  final List<(String, String, Widget?)> rows;

  const _KeyValueList({required this.rows});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (var i = 0; i < rows.length; i++)
          Container(
            constraints: BoxConstraints(minHeight: _sz(context, 40, 48)),
            decoration: BoxDecoration(
              border: i == rows.length - 1
                  ? null
                  : const Border(bottom: BorderSide(color: AppColors.border)),
            ),
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: _sz(context, 12, 16)),
              child: _FieldSelection(
                child: Row(
                  children: [
                    SizedBox(
                      width: _sz(context, 120, 150),
                      child: SelectableOverflowText(
                        rows[i].$1,
                        style: _labelStyle(context),
                      ),
                    ),
                    Expanded(
                      child: Row(
                        children: [
                          if (rows[i].$3 != null) ...[
                            rows[i].$3!,
                            const SizedBox(width: 8),
                          ],
                          Expanded(
                            child: SelectableOverflowText(
                              rows[i].$2,
                              style: _valueStyle(context),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _MetricGrid extends StatelessWidget {
  final List<(String, String)> metrics;

  const _MetricGrid({required this.metrics});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: _sz(context, 12, 16)),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final spacing = _sz(context, 12, 16);

          final isQualityConfiguration = metrics.length == 2;

          // Based on this grid's own available width (like the original
          // design), rather than Responsive.getDeviceType — this card
          // usually gets its full container width (whether that's a whole
          // stacked row or a share of a wide desktop row), so it rarely
          // needs to drop below the original single-row layout.
          final columns = isQualityConfiguration
              ? 2
              : constraints.maxWidth < 400
              ? (metrics.length > 1 ? 2 : 1)
              : constraints.maxWidth < 650
              ? (metrics.length > 3 ? 3 : metrics.length)
              : metrics.length;

          final width = isQualityConfiguration
              ? ((constraints.maxWidth - spacing) / 2).clamp(0.0, 212.0)
              : (constraints.maxWidth - spacing * (columns - 1)) / columns;

          return Wrap(
            spacing: spacing,
            runSpacing: spacing,
            children: [
              for (final metric in metrics)
                // Each text is a SelectableOverflowText (selected and copied in
                // full); the box keeps a minimum height and grows if needed.
                SizedBox(
                  width: width,
                  child: Container(
                    constraints: BoxConstraints(
                      minHeight: _sz(context, 76, 95),
                    ),
                    alignment: Alignment.center,
                    padding: EdgeInsets.symmetric(
                      vertical: _sz(context, 12, 24),
                      horizontal: 12,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEFEFEF),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: _FieldSelection(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          SelectableOverflowText(
                            metric.$1,
                            style: _labelStyle(context),
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 6),
                          SelectableOverflowText(
                            metric.$2,
                            style: _valueStyle(context).copyWith(
                              fontSize: _sz(context, 14, 16),
                              fontWeight: FontWeight.w700,
                            ),
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _DocumentRow extends StatefulWidget {
  final String label;
  final String url;
  final bool showLabel;

  const _DocumentRow({
    required this.label,
    required this.url,
    this.showLabel = true,
  });

  @override
  State<_DocumentRow> createState() => _DocumentRowState();
}

class _DocumentRowState extends State<_DocumentRow> {
  int? _fileSizeBytes;
  bool _isDownloading = false;

  @override
  void initState() {
    super.initState();
    _loadFileSize();
  }

  @override
  void didUpdateWidget(covariant _DocumentRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url) {
      _fileSizeBytes = null;
      _loadFileSize();
    }
  }

  String get _displayLabel =>
      widget.label == 'Agreement' ? 'Buyer Agreement' : widget.label;

  String get _fileName {
    final uri = Uri.tryParse(widget.url);
    if (uri == null || uri.pathSegments.isEmpty) return 'Document';

    final decodedPath = Uri.decodeComponent(uri.pathSegments.last);
    final storedName = decodedPath.split('/').last;
    return storedName.replaceFirst(RegExp(r'^\d+_[0-9a-fA-F-]{36}_'), '');
  }

  String get _fileExtension {
    final dot = _fileName.lastIndexOf('.');
    return dot < 0 ? '' : _fileName.substring(dot + 1).toLowerCase();
  }

  String get _fileNameWithoutExtension {
    final dot = _fileName.lastIndexOf('.');
    return dot < 0 ? _fileName : _fileName.substring(0, dot);
  }

  MimeType get _mimeType => switch (_fileExtension) {
    'pdf' => MimeType.pdf,
    'png' => MimeType.png,
    'jpg' || 'jpeg' || 'jfif' => MimeType.jpeg,
    'txt' => MimeType.text,
    'doc' || 'docx' => MimeType.microsoftWord,
    'xlsx' || 'xlsm' => MimeType.microsoftExcel,
    _ => MimeType.other,
  };

  String _formatFileSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    final kilobytes = bytes / 1024;
    if (kilobytes < 1024) {
      final value = kilobytes >= 10
          ? kilobytes.toStringAsFixed(0)
          : kilobytes.toStringAsFixed(1);
      return '$value KB';
    }
    final megabytes = kilobytes / 1024;
    final value = megabytes >= 10
        ? megabytes.toStringAsFixed(0)
        : megabytes.toStringAsFixed(1);
    return '$value MB';
  }

  Future<void> _loadFileSize() async {
    if (widget.url.isEmpty) return;
    final uri = Uri.tryParse(widget.url);
    if (uri == null) return;

    try {
      final response = await http.head(uri);
      final size = response.contentLength;
      if (mounted && size != null && size >= 0) {
        setState(() => _fileSizeBytes = size);
      }
    } catch (_) {
      // Filename and downloading still work if the host blocks HEAD requests.
    }
  }

  Future<void> _downloadDocument() async {
    if (_isDownloading || widget.url.isEmpty) return;
    final uri = Uri.tryParse(widget.url);
    if (uri == null) return;

    final messenger = ScaffoldMessenger.of(context);
    setState(() => _isDownloading = true);
    try {
      final response = await http.get(uri);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw Exception('HTTP ${response.statusCode}');
      }

      if (mounted) {
        setState(() => _fileSizeBytes = response.bodyBytes.length);
      }
      await FileSaver.instance.saveFile(
        name: _fileNameWithoutExtension,
        bytes: response.bodyBytes,
        fileExtension: _fileExtension,
        includeExtension: _fileExtension.isNotEmpty,
        mimeType: _mimeType,
      );
    } catch (_) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Could not download this document')),
      );
    } finally {
      if (mounted) setState(() => _isDownloading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final fontSize = _sz(context, 10, 12);
    return Container(
      height: _sz(context, 30, 36),
      decoration: BoxDecoration(
        color: const Color(0xFFEFEFEF),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Row(
        children: [
          if (widget.showLabel)
            Container(
              width: _sz(context, 110, 130),
              height: double.infinity,
              alignment: Alignment.centerLeft,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: const BoxDecoration(
                color: Color(0xFFD5D5D5),
                borderRadius: BorderRadius.only(
                  topLeft: Radius.circular(4),
                  bottomLeft: Radius.circular(4),
                ),
              ),
              child: SelectableOverflowText(
                _displayLabel,
                style: AppTextStyles.subText.copyWith(
                  fontSize: fontSize,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimary,
                ),
              ),
            ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Row(
                children: [
                  if (widget.url.isNotEmpty) ...[
                    Image.asset(
                      'assets/icons/pdf.png',
                      width: _sz(context, 15, 18),
                      height: _sz(context, 18, 22),
                    ),
                    const SizedBox(width: 8),
                  ],
                  Expanded(
                    child: Row(
                      children: [
                        Flexible(
                          child: SelectableOverflowText(
                            widget.url.isEmpty ? '—' : _fileName,
                            style: AppTextStyles.subText.copyWith(
                              fontSize: fontSize,
                              color: AppColors.textPrimary,
                            ),
                          ),
                        ),
                        if (_fileSizeBytes != null) ...[
                          const SizedBox(width: 4),
                          SelectableOverflowText(
                            '| ${_formatFileSize(_fileSizeBytes!)}',
                            style: AppTextStyles.subText.copyWith(
                              fontSize: fontSize,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (widget.url.isNotEmpty)
                    _isDownloading
                        ? SizedBox(
                            width: _sz(context, 26, 32),
                            height: _sz(context, 26, 32),
                            child: const Padding(
                              padding: EdgeInsets.all(8),
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                          )
                        : IconButton(
                            tooltip: 'Download document',
                            onPressed: _downloadDocument,
                            padding: EdgeInsets.zero,
                            constraints: BoxConstraints.tightFor(
                              width: _sz(context, 26, 32),
                              height: _sz(context, 26, 32),
                            ),
                            icon: Image.asset(
                              'assets/icons/downloadi.png',
                              width: _sz(context, 14, 18),
                              height: _sz(context, 14, 18),
                            ),
                          ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TinyTabs extends StatelessWidget {
  final List<String> labels;

  const _TinyTabs({required this.labels});

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 4,
      children: [
        for (var i = 0; i < labels.length; i++)
          Container(
            height: 22,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: i == 0 ? AppColors.primary : AppColors.buttonSecondaryBg,
              borderRadius: BorderRadius.circular(2),
              border: Border.all(color: AppColors.filterButtonBorder),
            ),
            child: Text(
              labels[i],
              style: AppTextStyles.statusPillText.copyWith(
                color: i == 0 ? Colors.white : AppColors.textBody,
                fontSize: 12,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
      ],
    );
  }
}

class _CertificateChip extends StatelessWidget {
  final String label;

  const _CertificateChip({required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: _sz(context, 130, 154),
      height: _sz(context, 22, 24),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: const Color(
          0x332084FF,
        ), // #2084FF with 20% opacity (33 hex = ~20%)
        borderRadius: BorderRadius.circular(999),
      ),
      child: SelectableOverflowText(
        label,
        style: AppTextStyles.statusPillText.copyWith(
          fontSize: _sz(context, 12, 14),
          color: AppColors.primary,
          fontWeight: FontWeight.w500,
        ),
      ),
    );
  }
}

class _StatusBadge extends StatelessWidget {
  final String label;

  const _StatusBadge({required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: _sz(context, 56, 66),
      height: _sz(context, 20, 24),
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      decoration: BoxDecoration(
        color: const Color(0xFFC4F0EA),
        borderRadius: BorderRadius.circular(16),
      ),
      child: SelectableOverflowText(
        label,
        style: AppTextStyles.statusPillText.copyWith(
          color: AppColors.statusApprovedText,
          fontSize: _sz(context, 12, 14),
          fontWeight: FontWeight.w500,
        ),
      ),
    );
  }
}

class _SectionIcon extends StatelessWidget {
  final IconData? icon;
  final String? asset;

  const _SectionIcon({this.icon, this.asset});

  @override
  Widget build(BuildContext context) {
    final box = _sz(context, 30, 40);
    final glyph = _sz(context, 16, 20);
    return Container(
      width: box,
      height: box,
      decoration: const BoxDecoration(
        color: Color(0xFFF1F1F1),
        shape: BoxShape.circle,
      ),
      child: Center(
        child: asset == null
            ? Icon(icon, size: glyph, color: AppColors.textSecondary)
            : Image.asset(asset!, width: glyph + 2, height: glyph + 2),
      ),
    );
  }
}

class _IconText extends StatelessWidget {
  final IconData icon;
  final String text;

  const _IconText({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        SizedBox(
          width: 20,
          height: 20,
          child: Icon(
            icon,
            size: _sz(context, 16, 18),
            color: AppColors.textPrimary,
          ),
        ),
        SizedBox(width: _sz(context, 8, 12)),
        Expanded(
          child: SelectableOverflowText(
            text,
            style: _valueStyle(context).copyWith(
              fontSize: _sz(context, 14, 18),
              fontWeight: FontWeight.w600,
              height: 1.2,
              letterSpacing: 0,
            ),
          ),
        ),
      ],
    );
  }
}

/// One label with its value (e.g. "Bank Name:" + "Sonali Bank"): a single
/// drag selects both and Ctrl+C copies both. Kept to one field so a drag
/// can't run into the neighbouring fields or cards.
class _FieldSelection extends StatelessWidget {
  final Widget child;

  const _FieldSelection({required this.child});

  @override
  Widget build(BuildContext context) => SelectableTextGroup(child: child);
}

class _CopyText extends StatelessWidget {
  final String label;
  final String value;

  const _CopyText({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Flexible(
          child: _FieldSelection(
            child: Row(
              children: [
                SelectableOverflowText('$label ', style: _labelStyle(context)),
                Flexible(
                  child: SelectableOverflowText(
                    value,
                    style: _valueStyle(context),
                  ),
                ),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(left: 4),
          child: InkWell(
            onTap: () {
              Clipboard.setData(ClipboardData(text: value));
              ScaffoldMessenger.of(
                context,
              ).showSnackBar(SnackBar(content: Text('Copied $value')));
            },
            child: const SizedBox(
              width: 14,
              height: 16,
              child: Icon(
                Icons.copy_outlined,
                size: 14,
                color: AppColors.textBody,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _CountryValue extends StatelessWidget {
  final String country;

  const _CountryValue({required this.country});

  @override
  Widget build(BuildContext context) {
    final details = _countryDetails(country);
    final flag = details.$1;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (flag != null) ...[
          _EmojiFlag(emoji: flag),
          const SizedBox(width: 8),
        ],
        Flexible(
          child: SelectableOverflowText(
            details.$2,
            style: _valueStyle(context),
          ),
        ),
      ],
    );
  }
}

class _EmojiFlag extends StatelessWidget {
  final String emoji;

  const _EmojiFlag({required this.emoji});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 24,
      height: 16,
      child: FittedBox(
        fit: BoxFit.contain,
        child: Text(emoji, style: const TextStyle(fontSize: 16, height: 1)),
      ),
    );
  }
}

class _TableText extends StatelessWidget {
  final String text;

  const _TableText(this.text);

  @override
  Widget build(BuildContext context) {
    return SelectableOverflowText(
      text,
      style: TextStyle(
        fontSize: _sz(context, 12, 14),
        fontWeight: FontWeight.w500,
        height: 1.2,
        letterSpacing: 0,
        color: Color(0xFF3E3E3E),
      ),
    );
  }
}

class _SeeListLink extends StatelessWidget {
  const _SeeListLink();

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        const Icon(Icons.list_alt, size: 16, color: AppColors.primary),
        const SizedBox(width: 6),
        Text('See List', style: AppTextStyles.tableLink),
      ],
    );
  }
}

class _VerticalDivider extends StatelessWidget {
  const _VerticalDivider();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 1,
      margin: const EdgeInsets.symmetric(horizontal: 18),
      color: AppColors.border,
    );
  }
}

String _orDash(String value) => value.trim().isEmpty ? '—' : value;

String _formatCountry(String value) => _countryDetails(value).$2;

(String?, String) _countryDetails(String value) {
  final country = value.trim();
  if (country.isEmpty) return (null, '—');

  const countries = <String, (String, String)>{
    'US': ('🇺🇸', 'United States'),
    'USA': ('🇺🇸', 'United States'),
    'UNITED STATES': ('🇺🇸', 'United States'),
    'UK': ('🇬🇧', 'United Kingdom'),
    'UNITED KINGDOM': ('🇬🇧', 'United Kingdom'),
    'GERMANY': ('🇩🇪', 'Germany'),
    'FRANCE': ('🇫🇷', 'France'),
    'INDIA': ('🇮🇳', 'India'),
    'CHINA': ('🇨🇳', 'China'),
    'BANGLADESH': ('🇧🇩', 'Bangladesh'),
    'CANADA': ('🇨🇦', 'Canada'),
    'AUSTRALIA': ('🇦🇺', 'Australia'),
    'UAE': ('🇦🇪', 'United Arab Emirates'),
    'UNITED ARAB EMIRATES': ('🇦🇪', 'United Arab Emirates'),
  };

  final match = countries[country.toUpperCase()];
  return match ?? (null, country);
}

String _formatCurrency(String value) {
  final currency = value.trim().toUpperCase();
  return currency.isEmpty ? '—' : currency;
}

Widget? _currencyFlag(String value) {
  final currency = value.trim().toUpperCase();
  const flags = <String, String>{
    'USD': '🇺🇸',
    'EUR': '🇪🇺',
    'GBP': '🇬🇧',
    'JPY': '🇯🇵',
    'CNY': '🇨🇳',
    'HKD': '🇭🇰',
    'SGD': '🇸🇬',
    'AUD': '🇦🇺',
    'CAD': '🇨🇦',
    'NZD': '🇳🇿',
    'CHF': '🇨🇭',
    'INR': '🇮🇳',
    'BDT': '🇧🇩',
    'PKR': '🇵🇰',
    'LKR': '🇱🇰',
    'MYR': '🇲🇾',
    'THB': '🇹🇭',
    'IDR': '🇮🇩',
    'VND': '🇻🇳',
    'KRW': '🇰🇷',
    'AED': '🇦🇪',
    'SAR': '🇸🇦',
    'QAR': '🇶🇦',
    'KWD': '🇰🇼',
    'BHD': '🇧🇭',
    'OMR': '🇴🇲',
    'TRY': '🇹🇷',
    'RUB': '🇷🇺',
    'ZAR': '🇿🇦',
    'BRL': '🇧🇷',
    'MXN': '🇲🇽',
    'NOK': '🇳🇴',
    'SEK': '🇸🇪',
    'DKK': '🇩🇰',
  };

  final flag = flags[currency];
  if (flag == null) return null;
  return _EmojiFlag(emoji: flag);
}

String _formatPhoneNumber(String value, String country) {
  final trimmed = value.trim();
  if (!trimmed.startsWith('+')) return trimmed;

  final digits = trimmed.replaceAll(RegExp(r'\D'), '');
  const countryCallingCodes = <String, String>{
    'United States': '1',
    'USA': '1',
    'Canada': '1',
    'United Kingdom': '44',
    'UK': '44',
    'Germany': '49',
    'France': '33',
    'Italy': '39',
    'Spain': '34',
    'China': '86',
    'Bangladesh': '880',
    'Australia': '61',
    'UAE': '971',
    'United Arab Emirates': '971',
  };

  var callingCode = countryCallingCodes[country.trim()];
  if (callingCode == null || !digits.startsWith(callingCode)) {
    callingCode = const [
      '971',
      '880',
      '86',
      '61',
      '49',
      '44',
      '39',
      '34',
      '33',
      '7',
      '1',
    ].where(digits.startsWith).firstOrNull;
  }
  if (callingCode == null || digits.length <= callingCode.length) {
    return trimmed;
  }

  final subscriber = digits.substring(callingCode.length);
  final groups = <String>[];
  var offset = 0;
  while (subscriber.length - offset > 4) {
    groups.add(subscriber.substring(offset, offset + 3));
    offset += 3;
  }
  groups.add(subscriber.substring(offset));

  return '+$callingCode ${groups.join('-')}';
}

String _formatDate(String value) {
  if (value.trim().isEmpty) return '—';
  final parsed = DateTime.tryParse(value);
  return parsed == null ? value : LabeledDateField.format(parsed);
}

String _formatAmount(double value) => value.toStringAsFixed(2);

// Laptop table sizing, the same as the cost sheet's (cost_details_page.dart):
// columns at 78% of their minimum width, 34px rows, tighter cell padding.
List<ForecastTableColumn> _scaledColumns(
  List<ForecastTableColumn> columns,
  bool isLaptop,
) {
  if (!isLaptop) return columns;
  return [
    for (final c in columns)
      ForecastTableColumn(
        label: c.label,
        flex: c.flex,
        minWidth: (c.minWidth * 0.78).clamp(40.0, double.infinity),
      ),
  ];
}

double? _tableRowHeight(bool isLaptop) => isLaptop ? 34.0 : null;

EdgeInsetsGeometry _tableCellPadding(bool isLaptop) => isLaptop
    ? const EdgeInsets.symmetric(horizontal: 4, vertical: 5)
    : const EdgeInsets.only(top: 10, right: 4, bottom: 10, left: 4);

/// [laptop] on the compact laptop breakpoint (1024–1820), [other] on the
/// rest — the same split the other dev pages use (Responsive.isLaptop).
double _sz(BuildContext context, double laptop, double other) =>
    Responsive.isLaptop(context) ? laptop : other;

TextStyle _labelStyle(BuildContext context) => AppTextStyles.tableData.copyWith(
  color: AppColors.textSecondary,
  fontSize: _sz(context, 12, 16),
  fontWeight: FontWeight.w400,
);

TextStyle _valueStyle(BuildContext context) => AppTextStyles.tableData.copyWith(
  color: AppColors.textPrimary,
  fontSize: _sz(context, 14, 18),
  fontWeight: FontWeight.w600,
);
