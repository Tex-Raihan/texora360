import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:texora360/widgets/selecting_and_copying_text.dart';
import 'package:texora_supplier/portal/models/pi_models.dart';
import 'package:texora_supplier/portal/models/pi_submission_row_model.dart';
import 'package:texora_supplier/portal/pages/booking_list/booking_list_details_page.dart';
import 'package:texora_supplier/supplier_paths.dart';
import 'package:texora_supplier/portal/widgets/pi_common_section.dart';

/// PI Status: read-only view of a returned or approved PI.
/// Opened as `SupplierPaths.piStatus?id=<bookingId>`.
///
const _dummyTerms = r'''PAYMENT:
1.PAYMENT MODE MUST BE IN USD THROUGH RTGS OR THROUGH IRREVOCABLE L/C AT 60/90DAYS SIGHT FROM THE DATE OF SHIPMENT
2.PAYMENT MUST BE MADE WITHIN THE DATE OF MATURITY, IF FAILED OVERDUE INTEREST TO BE PAID BY APPLICANT BANK AT 10%
3.AS PAYMENT CHARGE NO AMOUNT CAN BE DEDUCTED OTHER THAN DISCREPANCY CHARGE FROM THE BILL AMOUNT AT THE TIME OF PAYMENT
4.ALL BANK CHARGES INCLUDING RE-IMBURSEMENT FEES & COMMISSION ON APPLICANT SIDE
5.NO L/C WILL BE ENTERTAINED WHICH VALUE IS LESS THEN $1000
6.L/C EXPIRY DATE MUST BE 30 DAYS GREATER THAN THE DATE OF L/C SHIPMENT DATE
7.DOCUMENTS ACCEPTANCE MUST BE GIVEN WITHIN 20 WORKING DAYS FROM THE DATE OF SUBMISSION
FREIGHT:
8.FREIGHT CHARGE 3-5% OF PI VALUE
PI VALIDITY:
9.PI IS VALID FOR 1 MONTH FROM PI ISSUE DATE
SHIPMENT:
10.TRANSSHIPMENT/PARTIAL SHIPMENT ALLOWED
11.GOODS WILL BE DELIVERED AFTER 15 WORKING DAYS UPON RECEIVING THE L/C OR RTGS IN OUR ADVISING BANK
INCOTERMS:
13.SHIPPING TERMS: C&F FROM FACTORY || PACKING: STANDARD CARTON BOX
14.COUNTRY OF ORIGIN: BANGLADESH || MODE OF CURRIER: BY TRUCK
15.PARTIAL SUBMISSION OF ACCEPTANCE DOCUMENT IS ALLOWED IN CASE OF L/C VALUE OVER $20,000
16.CERTIFICATE OF ORIGIN/COUNTRY OF ORIGIN ISSUED BY BENEFICIARY ALSO ACCEPTABLE
17.H.S CODE SEWING THREAD# 5401 10 00 & ELASTIC# 5603 13 90, BIN NO# 000638547-0704
DEDO:
18.GARMENTS QTY TOLERANCE LEVEL WOULD BE 5% (+/-) WHICH MUST BE MENTIONED IN BBLC & UD
19.UP CONSUMPTION WILL MAKE BASED ON DEDOS INPUT OUTPUT COEFFICIENT
20.PRODUCT DESCRIPTION, QTY BOTH PCS & KG AND BENEFICIARY NAME MUST BE MENTIONED IN THE UD
21.UD HAS TO PLACE MINIMUM 07 DAYS BEFORE OF LC SHIPMENT DATE''';

const _dummyRemarks =
    "Lorem Ipsum is simply dummy text of the printing and typesetting industry. "
    "Lorem Ipsum has been the industry's standard dummy text ever since 1966, "
    "when designers at Letraset and James Mosley, the librarian at St Bride "
    "Printing Library in London, took a 1914 Cicero translation and scrambled "
    "it to make dummy text for Letraset's Body Type sheets. It has survived not "
    "only many decades, but also the leap into electronic typesetting, "
    "remaining essentially unchanged. It was popularised thanks to these sheets "
    "and more recently with desktop publishing software like Aldus PageMaker "
    "and Microsoft Word including versions of Lorem Ipsum.";

class PiStatusPage extends StatefulWidget {
  final String? bookingId;
  const PiStatusPage({super.key, this.bookingId});

  @override
  State<PiStatusPage> createState() => _PiStatusPageState();
}

class _PiStatusPageState extends State<PiStatusPage> {
  late PiStatus _status;
  late PiDetails _details;
  late List<PiLine> _lines;

  bool get _approved => _status == PiStatus.approved;
  String get _bookingId => _details.bookingId;
  late List<PiCharge> _charges;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant PiStatusPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.bookingId != widget.bookingId) {
      _load();
    }
  }

  void _load() {
    // Dummy lookup: real value will come from the API.
    final row = _findRow(widget.bookingId);
    _status = row?.status ?? PiStatus.returned;
    _details = piDetailsDummy();
    if (row != null) {
      _details.bookingId = row.bookingId;
      if (row.piNumber != null && row.piNumber!.isNotEmpty) {
        _details.piNumber = row.piNumber!;
      }
      _details.deliveryDate = row.requiredDate;
    } else {
      final id = widget.bookingId;
      if (id != null && id.isNotEmpty) _details.bookingId = id;
    }
    _lines = piLinesDummy(allOk: _approved);

    _charges = [
      PiCharge(name: 'Freight charge', amount: 320.24),
      PiCharge(name: 'Handling charge', amount: 260.00),
    ];
  }

  PiSubmissionRow? _findRow(String? id) {
    if (id == null || id.isEmpty) return null;
    for (final r in piSubmissionDummyRows) {
      if (r.bookingId == id || r.piNumber == id) return r;
    }
    return null;
  }

  void _resubmit() => context.go('${SupplierPaths.issuePi}?id=$_bookingId');
  void _viewPo() => context.go(SupplierPaths.poList);
  void _openBooking() => showBookingItemBiddingDialog(context, _bookingId);

  @override
  Widget build(BuildContext context) {
    return PiPageScaffold(
      header: PiPageHeader(
        title: 'PI Status',
        chip: PiStatusChip(
          kind: _approved ? PiChipKind.approved : PiChipKind.returned,
        ),
        crumbs: const ['Dashboard', 'PI Submission List', 'PI Status'],
        // 0 = Dashboard, 1 = PI Submission List, 2 = current page.
        onCrumbTap: (i) {
          if (i == 0) context.go(SupplierPaths.dashboard);
          if (i == 1) context.go(SupplierPaths.piSubmission);
        },
        actions: [
          if (_approved)
            PiActionButton(
              label: 'View PO',
              icon: Icons.visibility_outlined,
              onTap: _viewPo,
            )
          else
            PiActionButton(
              label: 'Resubmit PI',
              icon: Icons.published_with_changes_outlined,
              onTap: _resubmit,
            ),
        ],
      ),
      body: AppSelectionArea(
        child: Column(
          children: [
            PiCommonSection(
              mode: _approved ? PiLinesMode.approved : PiLinesMode.returned,
              details: _details,
              lines: _lines,
              linesTitle: _approved ? 'Booking Breakdown' : 'PI lines',
              onBookingTap: _openBooking,
              charges: _charges,
              onExport: () {}, // TODO: export invoice
              onPrint: () {}, // TODO: print invoice
              onUsnTap: (line) {}, // TODO: open USN details
              // currencyFlag: Image.asset('assets/icons/us_flag.png', width: 18),
            ),
            const SizedBox(height: 16), // <- new
            PiOthersCard(
              // <- new
              files: const [
                PiAttachment(name: 'Reference.pdf', sizeLabel: '2 MB'),
              ],
              terms: _dummyTerms,
              remarks: _dummyRemarks,
              onOpenFile: (f) {}, // TODO: open the file
              onDownloadFile: (f) {}, // TODO: download the file
            ),
            if (_approved)
              const SizedBox(height: 24)
            else
              PiBottomBar(
                children: [
                  PiActionButton(
                    label: 'Resubmit PI',
                    icon: Icons.published_with_changes_outlined,
                    height: 40,
                    onTap: _resubmit,
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
