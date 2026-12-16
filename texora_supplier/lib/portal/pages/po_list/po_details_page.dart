import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:texora360/theme/app_colors.dart';
import 'package:texora360/theme/app_text_styles.dart';
import 'package:texora360/utility/responsive.dart';
import 'package:texora360/widgets/breadcrumb.dart';
import 'package:texora360/widgets/icon_widgets.dart';
import 'package:texora360/widgets/selecting_and_copying_text.dart';
import 'package:texora360/widgets/universal_table_widget.dart';
import 'package:texora_supplier/portal/models/pi_models.dart';
import 'package:texora_supplier/portal/models/po_list_row_model.dart';
import 'package:texora_supplier/portal/pages/booking_list/booking_list_details_page.dart';
import 'package:texora_supplier/portal/supplier_portal_layout.dart';
import 'package:texora_supplier/supplier_paths.dart';


class PoDetailsPage extends StatefulWidget {
  const PoDetailsPage({super.key, this.poNumber});

  final String? poNumber;

  @override
  State<PoDetailsPage> createState() => _PoDetailsPageState();
}

class _PoDetailsPageState extends State<PoDetailsPage> {
  bool _accepted = false;

  void _acceptPo(String poNumber) {
    if (_accepted) return;
    setState(() => _accepted = true);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text('PO $poNumber accepted')));
  }

  void _toast(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final po = findPo(widget.poNumber);
    final padding = Responsive.isDesktop(context)
        ? const EdgeInsets.all(16)
        : Responsive.pagePadding(context);

    return SupplierPortalLayout(
      content: AppSelectionArea(
        child: SafeArea(
          child: Padding(
            padding: padding,
            child: po == null
                ? _NotFound(poNumber: widget.poNumber)
                : _buildBody(context, poDetailsFor(po)),
          ),
        ),
      ),
    );
  }

  Widget _buildBody(BuildContext context, PoDetailsData data) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Header(
          accepted: _accepted,
          onAccept: () => _acceptPo(data.po.poNumber),
        ),
        const SizedBox(height: 16),
        Expanded(
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _CompanySummaryCard(data: data),
                const SizedBox(height: 16),
                LayoutBuilder(
                  builder: (context, constraints) {
                    if (constraints.maxWidth >= 960) {
                      return IntrinsicHeight(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(
                              flex: 52,
                              child: _BuyerAndDeliveryCard(data: data),
                            ),
                            const SizedBox(width: 16),
                            Expanded(
                              flex: 48,
                              child: _TermsAndQrCard(data: data),
                            ),
                          ],
                        ),
                      );
                    }
                    return Column(
                      children: [
                        _BuyerAndDeliveryCard(data: data),
                        const SizedBox(height: 16),
                        _TermsAndQrCard(data: data),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 16),
                _BreakdownCard(
                  lines: data.lines,
                  onExport: () => _toast('Export Invoice: ${data.po.poNumber}'),
                  onPrint: () => _toast('Print Invoice: ${data.po.poNumber}'),
                ),
                const SizedBox(height: 20),
                Center(
                  child: _AcceptButton(
                    accepted: _accepted,
                    height: 40,
                    onTap: () => _acceptPo(data.po.poNumber),
                  ),
                ),
                const SizedBox(height: 12),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
// Header
// ═══════════════════════════════════════════════════════════════════

class _Header extends StatelessWidget {
  const _Header({required this.accepted, required this.onAccept});

  final bool accepted;
  final VoidCallback onAccept;

  @override
  Widget build(BuildContext context) {
    final titleBlock = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('PO Details', style: Responsive.pageTitleStyle(context)),
        const SizedBox(height: 4),
        Breadcrumb(
          crumbs: const ['Dashboard', 'PO list', 'PO Details'],
          onCrumbTap: (i) {
            if (i == 0) context.go(SupplierPaths.dashboard);
            if (i == 1) context.go(SupplierPaths.poList);
          },
        ),
      ],
    );

    final acceptBtn = _AcceptButton(accepted: accepted, onTap: onAccept);

    
    final icons = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        NotificationIconButton(hasUnread: true, onTap: () {}),
        ChatIconButton(hasUnread: true, onTap: () {}),
      ],
    );

    if (Responsive.isMobile(context)) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          titleBlock,
          const SizedBox(height: 12),
          Row(
            children: [
              acceptBtn,
              const Spacer(),
              icons,
            ],
          ),
        ],
      );
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(child: titleBlock),
        acceptBtn,
        const SizedBox(width: 20),
        icons,
      ],
    );
  }
}

class _AcceptButton extends StatelessWidget {
  const _AcceptButton({
    required this.accepted,
    required this.onTap,
    this.height,
  });

  final bool accepted;
  final VoidCallback onTap;
  final double? height;

  @override
  Widget build(BuildContext context) {
    final spec = Responsive.actionButtonSpec(context);
    return Material(
      color: accepted ? AppColors.statusGoodText : AppColors.buttonBg,
      borderRadius: BorderRadius.circular(spec.borderRadius),
      child: InkWell(
        borderRadius: BorderRadius.circular(spec.borderRadius),
        onTap: onTap,
        child: Container(
          height: height ?? spec.height,
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.check, size: 16, color: Colors.white),
              const SizedBox(width: 6),
              Text(
                accepted ? 'Accepted' : 'Accept',
                style: AppTextStyles.buttonPrimary.copyWith(
                  fontSize: spec.fontSize,
                  fontWeight: spec.fontWeight,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
// Company & PO Summary Card
// ═══════════════════════════════════════════════════════════════════

class _CompanySummaryCard extends StatelessWidget {
  const _CompanySummaryCard({required this.data});

  final PoDetailsData data;

  @override
  Widget build(BuildContext context) {
    final isLaptop = Responsive.isLaptop(context);
    final po = data.po;

    final companyBlock = Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Image.asset(
          data.companyLogoAsset,
          width: isLaptop ? 56 : 68,
          height: isLaptop ? 56 : 68,
          fit: BoxFit.contain,
          errorBuilder: (_, _, _) => CircleAvatar(
            radius: isLaptop ? 28 : 34,
            backgroundColor: AppColors.dropdownBg,
            child: Icon(
              Icons.business,
              color: AppColors.textSecondary,
              size: isLaptop ? 26 : 32,
            ),
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                data.companyName,
                style: AppTextStyles.sectionTitle.copyWith(
                  fontSize: isLaptop ? 16 : 18,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                data.companyAddress.replaceAll('\n', ' '),
                style: AppTextStyles.subText.copyWith(
                  fontSize: isLaptop ? 11 : 12,
                  color: AppColors.textSecondary,
                  height: 1.35,
                ),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 16,
                runSpacing: 4,
                children: [
                  _IconInfo(Icons.phone_outlined, data.phone),
                  _IconInfo(Icons.mail_outline, data.email),
                ],
              ),
            ],
          ),
        ),
      ],
    );

    final refs = Wrap(
      spacing: isLaptop ? 28 : 48,
      runSpacing: 12,
      children: [
        _RefField(
          label: 'Po Number:',
          value: po.poNumber,
          isLink: true,
        ),
        _RefField(
          label: 'PO Date:',
          value: poFmtFullDate(po.poDate),
        ),
        _RefField(
          label: 'Booking Ref:',
          value: po.bookingId,
          isLink: true,
          onTap: () => showBookingItemBiddingDialog(context, po.bookingId),
        ),
        _RefField(
          label: 'PI Ref:',
          value: po.piNumber,
          isLink: true,
          onTap: () => context.go(
            '${SupplierPaths.piStatus}'
            '?id=${Uri.encodeQueryComponent(po.bookingId)}',
          ),
        ),
      ],
    );

    return _Card(
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth >= 960) {
            return Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(flex: 5, child: companyBlock),
                const SizedBox(width: 24),
                Expanded(
                  flex: 5,
                  child: Align(alignment: Alignment.centerLeft, child: refs),
                ),
              ],
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              companyBlock,
              const SizedBox(height: 16),
              refs,
            ],
          );
        },
      ),
    );
  }
}

class _RefField extends StatelessWidget {
  const _RefField({
    required this.label,
    required this.value,
    this.isLink = false,
    this.onTap,
  });

  final String label;
  final String value;
  final bool isLink;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final isLaptop = Responsive.isLaptop(context);
    final text = Text(
      value,
      style: AppTextStyles.dashboardTableData.copyWith(
        fontSize: isLaptop ? 12 : 14,
        color: isLink ? AppColors.primary : AppColors.textPrimary,
        decoration: isLink ? TextDecoration.underline : null,
        decorationColor: AppColors.primary,
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: AppTextStyles.subText.copyWith(
            fontSize: isLaptop ? 10 : 11,
            color: AppColors.textSecondary,
          ),
        ),
        const SizedBox(height: 4),
        if (onTap != null) InkWell(onTap: onTap, child: text) else text,
      ],
    );
  }
}

class _IconInfo extends StatelessWidget {
  const _IconInfo(this.icon, this.text);

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(icon, size: 14, color: AppColors.textSecondary),
      const SizedBox(width: 5),
      Text(
        text,
        style: AppTextStyles.subText.copyWith(
          fontSize: 12,
          color: AppColors.textPrimary,
          fontWeight: FontWeight.w400,
        ),
      ),
    ],
  );
}

// ═══════════════════════════════════════════════════════════════════
// Buyer & Delivery + Terms & QR Cards
// ═══════════════════════════════════════════════════════════════════

class _BuyerAndDeliveryCard extends StatelessWidget {
  const _BuyerAndDeliveryCard({required this.data});

  final PoDetailsData data;

  @override
  Widget build(BuildContext context) {
    final isLaptop = Responsive.isLaptop(context);
    final labelStyle = AppTextStyles.subText.copyWith(
      fontSize: isLaptop ? 10 : 11,
      color: AppColors.textSecondary,
      fontWeight: FontWeight.w400,
    );
    final titleStyle = AppTextStyles.dashboardTableData.copyWith(
      fontSize: isLaptop ? 13 : 14,
      fontWeight: FontWeight.w600,
      color: AppColors.textPrimary,
    );
    final bodyStyle = AppTextStyles.subText.copyWith(
      fontSize: isLaptop ? 11 : 12,
      color: AppColors.textSecondary,
      fontWeight: FontWeight.w400,
      height: 1.35,
    );

    Widget block(String label, List<Widget> children) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: labelStyle),
        const SizedBox(height: 4),
        ...children,
      ],
    );

    return _Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Buyer and delivery',
            style: AppTextStyles.sectionTitle.copyWith(
              fontSize: isLaptop ? 15 : 16,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    block('Invoice To:', [
                      Text(data.invoiceToName, style: titleStyle),
                      const SizedBox(height: 4),
                      Text(data.invoiceToAddress, style: bodyStyle),
                    ]),
                    const SizedBox(height: 16),
                    block('Contact Person:', [
                      Text(data.contactPerson, style: titleStyle),
                      const SizedBox(height: 6),
                      _IconInfo(Icons.phone_outlined, data.phone),
                      const SizedBox(height: 4),
                      _IconInfo(Icons.mail_outline, data.email),
                    ]),
                  ],
                ),
              ),
              const SizedBox(width: 24),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    block('Shipping Address:', [
                      Text(data.shippingName, style: titleStyle),
                      const SizedBox(height: 4),
                      Text(data.shippingAddress, style: bodyStyle),
                    ]),
                    const SizedBox(height: 16),
                    block('Delivery Location:', [
                      Text(data.deliveryLocation, style: titleStyle),
                    ]),
                    const SizedBox(height: 12),
                    block('Required Delivery Date:', [
                      Text(
                        poFmtFullDate(data.po.deliveryDate),
                        style: titleStyle.copyWith(fontWeight: FontWeight.w500),
                      ),
                    ]),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _TermsAndQrCard extends StatelessWidget {
  const _TermsAndQrCard({required this.data});

  final PoDetailsData data;

  void _showFullTerms(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: Text(
          'Payment Terms',
          style: AppTextStyles.sectionTitle.copyWith(
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
        ),
        content: SizedBox(
          width: 480,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var i = 0; i < data.paymentTerms.length; i++) ...[
                if (i > 0) const SizedBox(height: 8),
                Text(
                  '${i + 1}. ${data.paymentTerms[i]}',
                  style: AppTextStyles.tableData.copyWith(
                    fontWeight: FontWeight.w400,
                    height: 1.45,
                  ),
                ),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isLaptop = Responsive.isLaptop(context);
    final termStyle = AppTextStyles.subText.copyWith(
      fontSize: isLaptop ? 11 : 12,
      color: AppColors.textSecondary,
      fontWeight: FontWeight.w400,
      height: 1.4,
    );

    final third = data.paymentTerms.length >= 3 ? data.paymentTerms[2] : '';
    final shortThird = third.length > 96
        ? '${third.substring(0, 96)}... '
        : '$third ';

    final termsBlock = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Terms & Condition',
          style: AppTextStyles.sectionTitle.copyWith(
            fontSize: isLaptop ? 15 : 16,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 10),
        Text(
          'Payment Terms',
          style: AppTextStyles.subText.copyWith(
            fontSize: isLaptop ? 11 : 12,
            color: AppColors.textSecondary,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 6),
        if (data.paymentTerms.isNotEmpty)
          Text('1. ${data.paymentTerms[0]}', style: termStyle),
        if (data.paymentTerms.length >= 2)
          Text('2. ${data.paymentTerms[1]}', style: termStyle),
        if (data.paymentTerms.length >= 3)
          Text.rich(
            TextSpan(
              style: termStyle,
              children: [
                TextSpan(text: '3. $shortThird'),
                TextSpan(
                  text: 'See more',
                  style: termStyle.copyWith(
                    color: AppColors.primary,
                    fontWeight: FontWeight.w500,
                  ),
                  recognizer: TapGestureRecognizer()
                    ..onTap = () => _showFullTerms(context),
                ),
              ],
            ),
          ),
      ],
    );

    final qrBlock = Column(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Text(
          'Scan Me',
          style: AppTextStyles.sectionTitle.copyWith(
            fontSize: isLaptop ? 14 : 15,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 10),
        _QrCodeBox(data: data.qrData, size: isLaptop ? 112 : 128),
      ],
    );

    return _Card(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: termsBlock),
          const SizedBox(width: 20),
          qrBlock,
        ],
      ),
    );
  }
}

///  QR matrix painter 
class _QrCodeBox extends StatelessWidget {
  const _QrCodeBox({required this.data, required this.size});

  final String data;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      padding: const EdgeInsets.all(6),
      color: Colors.white,
      child: CustomPaint(painter: _QrMatrixPainter(seedText: data)),
    );
  }
}

class _QrMatrixPainter extends CustomPainter {
  const _QrMatrixPainter({required this.seedText});

  final String seedText;

  static const int _n = 25;

  @override
  void paint(Canvas canvas, Size size) {
    final cell = size.width / _n;
    final dark = Paint()..color = Colors.black;

    bool inFinder(int r, int c) =>
        (r < 8 && c < 8) || (r < 8 && c >= _n - 8) || (r >= _n - 8 && c < 8);

    void drawFinder(int top, int left) {
      canvas.drawRect(
        Rect.fromLTWH(left * cell, top * cell, 7 * cell, 7 * cell),
        dark,
      );
      canvas.drawRect(
        Rect.fromLTWH(
          (left + 1) * cell,
          (top + 1) * cell,
          5 * cell,
          5 * cell,
        ),
        Paint()..color = Colors.white,
      );
      canvas.drawRect(
        Rect.fromLTWH(
          (left + 2) * cell,
          (top + 2) * cell,
          3 * cell,
          3 * cell,
        ),
        dark,
      );
    }

    drawFinder(0, 0);
    drawFinder(0, _n - 7);
    drawFinder(_n - 7, 0);

    var hash = 2166136261;
    for (final code in seedText.codeUnits) {
      hash ^= code;
      hash = (hash * 16777619) & 0x7fffffff;
    }

    for (var r = 0; r < _n; r++) {
      for (var c = 0; c < _n; c++) {
        if (inFinder(r, c)) continue;
        
        if (r == 6 || c == 6) {
          if ((r + c) % 2 == 0) {
            canvas.drawRect(
              Rect.fromLTWH(c * cell, r * cell, cell, cell),
              dark,
            );
          }
          continue;
        }
        if (r >= 16 && r <= 20 && c >= 16 && c <= 20) {
          final dr = (r - 18).abs();
          final dc = (c - 18).abs();
          if (dr == 2 || dc == 2 || (dr == 0 && dc == 0)) {
            canvas.drawRect(
              Rect.fromLTWH(c * cell, r * cell, cell, cell),
              dark,
            );
          }
          continue;
        }
        // Leave small quiet center area for clean visual balance.
        if (r >= 10 && r <= 14 && c >= 10 && c <= 14) continue;

        final bit = ((hash ^ (r * 31 + c * 17)) + r * c) % 11;
        if (bit < 5) {
          canvas.drawRect(
            Rect.fromLTWH(c * cell, r * cell, cell, cell),
            dark,
          );
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant _QrMatrixPainter old) => old.seedText != seedText;
}

// ═══════════════════════════════════════════════════════════════════
// Booking Breakdown Table
// ═══════════════════════════════════════════════════════════════════

const List<int> _breakdownFlex = [48, 150, 145, 145, 165, 145, 195, 195, 145];

class _BreakdownCard extends StatelessWidget {
  const _BreakdownCard({
    required this.lines,
    required this.onExport,
    required this.onPrint,
  });

  final List<PoBreakdownLine> lines;
  final VoidCallback onExport;
  final VoidCallback onPrint;

  Widget _readOnlyBox(
    BuildContext context, {
    required String value,
    required String suffix,
    required double boxWidth,
  }) {
    final style = Responsive.tableRowText(context, AppTextStyles.tableData);
    return Row(
      children: [
        Container(
          width: boxWidth,
          height: 24,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          alignment: Alignment.centerLeft,
          decoration: BoxDecoration(
            color: AppColors.dropdownBg,
            borderRadius: BorderRadius.circular(4),
          ),
          child: Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: style,
          ),
        ),
        const SizedBox(width: 8),
        Text(suffix, style: style),
      ],
    );
  }

  List<UniversalListColumn<PoBreakdownLine>> _columns() {
    final f = _breakdownFlex;
    return [
      UniversalListColumn<PoBreakdownLine>(
        label: 'SL',
        flex: f[0],
        textAlign: TextAlign.center,
        valueOf: (l) => l.sl.toString().padLeft(2, '0'),
      ),
      UniversalListColumn<PoBreakdownLine>(
        label: 'USN',
        flex: f[1],
        valueOf: (l) => l.usn,
        cellBuilder: (context, l) => Text(
          l.usn,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Responsive.tableRowText(context, AppTextStyles.tableLink)
              .copyWith(
                decoration: TextDecoration.underline,
                decorationColor: AppColors.primary,
              ),
        ),
      ),
      UniversalListColumn<PoBreakdownLine>(
        label: 'PO No.',
        flex: f[2],
        valueOf: (l) => l.poNo,
      ),
      UniversalListColumn<PoBreakdownLine>(
        label: 'Booking Qty',
        flex: f[3],
        valueOf: (l) => '${piFmtInt(l.bookingQty)} PCs',
      ),
      UniversalListColumn<PoBreakdownLine>(
        label: 'Approved Unit Price',
        flex: f[4],
        valueOf: (l) => l.approvedUnitPrice.toStringAsFixed(5),
      ),
      UniversalListColumn<PoBreakdownLine>(
        label: 'Required Date',
        flex: f[5],
        valueOf: (l) => piFmtDate(l.requiredDate),
      ),
      UniversalListColumn<PoBreakdownLine>(
        label: 'PI QTY',
        flex: f[6],
        valueOf: (l) => piFmtInt(l.piQty),
        cellBuilder: (context, l) => _readOnlyBox(
          context,
          value: piFmtInt(l.piQty),
          suffix: 'PCs',
          boxWidth: 88,
        ),
      ),
      UniversalListColumn<PoBreakdownLine>(
        label: 'PI Unit Price',
        flex: f[7],
        valueOf: (l) => l.piUnitPrice.toStringAsFixed(5),
        cellBuilder: (context, l) => _readOnlyBox(
          context,
          value: l.piUnitPrice.toStringAsFixed(5),
          suffix: l.currency,
          boxWidth: 88,
        ),
      ),
      UniversalListColumn<PoBreakdownLine>(
        label: 'PI Value',
        flex: f[8],
        valueOf: (l) => piFmtMoney(l.piValue),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final isLaptop = Responsive.isLaptop(context);
    final totalBooking = lines.fold<int>(0, (s, l) => s + l.bookingQty);
    final totalPiQty = lines.fold<int>(0, (s, l) => s + l.piQty);
    final totalValue = lines.fold<double>(0, (s, l) => s + l.piValue);

    return _Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Booking Breakdown',
                  style: AppTextStyles.sectionTitle.copyWith(
                    fontSize: isLaptop ? 15 : 16,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              _ToolButton(
                icon: Icons.download_outlined,
                label: 'Export Invoice',
                onTap: onExport,
              ),
              const SizedBox(width: 12),
              _ToolButton(
                icon: Icons.print_outlined,
                label: 'Print Invoice',
                onTap: onPrint,
              ),
            ],
          ),
          const SizedBox(height: 14),
          Container(
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              border: Border.all(color: AppColors.border),
              borderRadius: BorderRadius.circular(8),
            ),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final minWidth = isLaptop ? 1150.0 : 1350.0;
                final tableWidth = constraints.maxWidth < minWidth
                    ? minWidth
                    : constraints.maxWidth;
                return SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: SizedBox(
                    width: tableWidth,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        UniversalTableWidget<PoBreakdownLine>(
                          pageKey: 'supplier_po_breakdown',
                          rows: lines,
                          columns: _columns(),
                          rowHeight: 44,
                          headerHeight: 44,
                          autoRowHeight: true,
                        ),
                        _TotalRow(
                          totalBooking: totalBooking,
                          totalPiQty: totalPiQty,
                          totalValue: totalValue,
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _TotalRow extends StatelessWidget {
  const _TotalRow({
    required this.totalBooking,
    required this.totalPiQty,
    required this.totalValue,
  });

  final int totalBooking;
  final int totalPiQty;
  final double totalValue;

  @override
  Widget build(BuildContext context) {
    final style = AppTextStyles.fieldLabel.copyWith(
      fontSize: Responsive.isLaptop(context) ? 12 : 14,
      fontWeight: FontWeight.w600,
      color: AppColors.textPrimary,
    );

    // Totals sit under: Booking Qty (3), PI QTY (6), PI Value (8).
    final values = <int, Widget>{
      3: Text(piFmtInt(totalBooking), style: style),
      6: Text(piFmtInt(totalPiQty), style: style),
      8: Text(
        piFmtMoney(totalValue),
        style: style.copyWith(color: AppColors.primary),
      ),
    };

    final f = _breakdownFlex;
    return Container(
      height: 44,
      decoration: const BoxDecoration(
        color: AppColors.sizeSubHeaderBg,
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      child: Row(
        children: [
          Expanded(
            flex: f[0] + f[1],
            child: Center(child: Text('Total', style: style)),
          ),
          for (var i = 2; i < f.length; i++)
            Expanded(
              flex: f[i],
              child: Padding(
                padding: const EdgeInsets.only(left: 8),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: values[i] ?? const SizedBox.shrink(),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _ToolButton extends StatelessWidget {
  const _ToolButton({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.dropdownBg,
      borderRadius: BorderRadius.circular(4),
      child: InkWell(
        borderRadius: BorderRadius.circular(4),
        onTap: onTap,
        child: Container(
          height: 32,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            border: Border.all(color: AppColors.border),
            borderRadius: BorderRadius.circular(4),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 15, color: AppColors.textPrimary),
              const SizedBox(width: 6),
              Text(
                label,
                style: AppTextStyles.tableData.copyWith(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
// Shared Card & Not Found
// ═══════════════════════════════════════════════════════════════════

class _Card extends StatelessWidget {
  const _Card({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.border),
      ),
      child: child,
    );
  }
}

class _NotFound extends StatelessWidget {
  const _NotFound({this.poNumber});

  final String? poNumber;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text('PO Details', style: Responsive.pageTitleStyle(context)),
      const SizedBox(height: 16),
      Text(
        poNumber == null || poNumber!.isEmpty
            ? 'No PO selected. Open one from the PO list.'
            : 'PO $poNumber was not found.',
        style: AppTextStyles.sectionTitle,
      ),
      const SizedBox(height: 12),
      TextButton(
        onPressed: () => context.go(SupplierPaths.poList),
        child: const Text('Back to PO list'),
      ),
    ],
  );
}
