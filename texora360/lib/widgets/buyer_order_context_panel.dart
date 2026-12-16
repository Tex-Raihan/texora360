// import 'package:flutter/material.dart';

// import '../model/client/client.dart';
// import '../theme/app_colors.dart';
// import '../utility/responsive.dart';
// import 'collapsible_card_widget.dart';
// import 'selecting_and_copying_text.dart';

// /// What booking an order for the selected buyer carries, from
// /// GET /buyers/:id/order-context: the legal entity, the bill-to entity and
// /// the payer — which supplies the payment terms and carries the credit
// /// exposure — with its terms, cap and headroom, plus the primary PO contact.
// ///
// /// Shown on the New Order form under the buyer picker. [orderContext] is
// /// null while [loading], or when loading failed ([error], with [onRetry]).
// class BuyerOrderContextPanel extends StatelessWidget {
//   final ClientOrderContext? orderContext;
//   final bool loading;
//   final String? error;
//   final VoidCallback? onRetry;

//   const BuyerOrderContextPanel({
//     super.key,
//     this.orderContext,
//     this.loading = false,
//     this.error,
//     this.onRetry,
//   });

//   @override
//   Widget build(BuildContext context) {
//     final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;
//     return CollapsibleCard(
//       title: 'Buyer Order Context',
//       child: Padding(
//         padding: EdgeInsets.fromLTRB(
//           isLaptop ? 12 : 16,
//           0,
//           isLaptop ? 12 : 16,
//           isLaptop ? 12 : 16,
//         ),
//         child: _body(isLaptop),
//       ),
//     );
//   }

//   Widget _body(bool isLaptop) {
//     if (loading) {
//       return const Padding(
//         padding: EdgeInsets.symmetric(vertical: 12),
//         child: Center(
//           child: SizedBox(
//             width: 20,
//             height: 20,
//             child: CircularProgressIndicator(strokeWidth: 2),
//           ),
//         ),
//       );
//     }
//     if (error != null) {
//       return Row(
//         children: [
//           Expanded(
//             child: Text(
//               'Could not load the buyer\'s order context: $error',
//               style: const TextStyle(color: AppColors.statusAtRiskText),
//             ),
//           ),
//           if (onRetry != null)
//             TextButton(onPressed: onRetry, child: const Text('Retry')),
//         ],
//       );
//     }
//     final ctx = orderContext;
//     if (ctx == null) return const SizedBox.shrink();

//     final exposure = _mainExposure(ctx.exposures);
//     final headroomLow = exposure != null && exposure.headroom <= 0;
//     final items = <Widget>[
//       _ContextItem(
//         label: 'Legal Entity',
//         value: _entityName(ctx.buyer),
//         isLaptop: isLaptop,
//       ),
//       _ContextItem(
//         label: 'Bill-to Entity',
//         value: _entityName(ctx.billTo),
//         isLaptop: isLaptop,
//       ),
//       _ContextItem(
//         label: 'Payer',
//         value: _entityName(ctx.payer),
//         isLaptop: isLaptop,
//       ),
//       _ContextItem(
//         label: 'Payment Terms',
//         value: _paymentTerms(ctx.paymentTerms),
//         hint: ctx.paymentTerms.length > 1
//             ? '+${ctx.paymentTerms.length - 1} more'
//             : null,
//         isLaptop: isLaptop,
//       ),
//       _ContextItem(
//         label: 'Credit Cap',
//         value: exposure == null
//             ? 'Not set'
//             : _money(exposure.currency, exposure.exposureCap),
//         isLaptop: isLaptop,
//       ),
//       _ContextItem(
//         label: 'Headroom',
//         value: exposure == null
//             ? '—'
//             : _money(exposure.currency, exposure.headroom),
//         valueColor: headroomLow ? AppColors.statusAtRiskText : null,
//         hint: headroomLow ? 'No headroom left' : null,
//         isLaptop: isLaptop,
//       ),
//       _ContextItem(
//         label: 'Primary PO Contact',
//         value: _contact(ctx.primaryContacts['PO']),
//         hint: _contactReach(ctx.primaryContacts['PO']),
//         isLaptop: isLaptop,
//       ),
//     ];

//     return Column(
//       crossAxisAlignment: CrossAxisAlignment.stretch,
//       children: [
//         if (!ctx.selectable)
//           Container(
//             margin: const EdgeInsets.only(bottom: 12),
//             padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
//             decoration: BoxDecoration(
//               color: AppColors.statusCriticalBg,
//               borderRadius: BorderRadius.circular(6),
//             ),
//             child: Text(
//               '${_entityName(ctx.buyer)} is not active or its setup is '
//               'incomplete — finish it in Buyer master before booking orders.',
//               style: const TextStyle(color: AppColors.statusCriticalText),
//             ),
//           ),
//         LayoutBuilder(
//           builder: (context, constraints) {
//             final columns = constraints.maxWidth >= 1100
//                 ? 4
//                 : constraints.maxWidth >= 640
//                 ? 2
//                 : 1;
//             final gap = isLaptop ? 12.0 : 20.0;
//             final width =
//                 (constraints.maxWidth - gap * (columns - 1)) / columns;
//             return Wrap(
//               spacing: gap,
//               runSpacing: isLaptop ? 12 : 16,
//               children: [
//                 for (final item in items) SizedBox(width: width, child: item),
//               ],
//             );
//           },
//         ),
//       ],
//     );
//   }

//   static String _entityName(ClientEntityRef e) {
//     if (e.clientLegalName.trim().isNotEmpty) return e.clientLegalName;
//     if (e.buyerName.trim().isNotEmpty) return e.buyerName;
//     return '—';
//   }

//   static String _paymentTerms(List<ClientPaymentTerm> terms) {
//     if (terms.isEmpty) return 'Not set';
//     final t = terms.first;
//     return [
//       t.paymentTerms,
//       if (t.countDaysFrom.trim().isNotEmpty) 'from ${t.countDaysFrom}',
//       t.incoterm,
//     ].where((s) => s.trim().isNotEmpty).join(' · ');
//   }

//   /// The exposure line for the payer as a whole (no factory), or the first.
//   static ClientExposure? _mainExposure(List<ClientExposure> rows) {
//     if (rows.isEmpty) return null;
//     return rows.firstWhere(
//       (r) => r.factoryId == null && r.factory.trim().isEmpty,
//       orElse: () => rows.first,
//     );
//   }

//   static String _contact(ClientContact? c) {
//     if (c == null || c.contactName.trim().isEmpty) return 'Not set';
//     return c.designation.trim().isEmpty
//         ? c.contactName
//         : '${c.contactName} (${c.designation})';
//   }

//   static String? _contactReach(ClientContact? c) {
//     if (c == null) return null;
//     final parts = [
//       c.email,
//       c.telephone,
//     ].where((s) => s.trim().isNotEmpty).toList();
//     return parts.isEmpty ? null : parts.join(' · ');
//   }

//   static String _money(String currency, double amount) {
//     final negative = amount < 0;
//     final whole = amount.abs().round().toString();
//     final grouped = whole.replaceAllMapped(
//       RegExp(r'\B(?=(\d{3})+(?!\d))'),
//       (_) => ',',
//     );
//     final code = currency.trim().isEmpty ? '' : '${currency.trim()} ';
//     return '$code${negative ? '-' : ''}$grouped';
//   }
// }

// /// What adding a PO needs to know about the order's buyer (#1850): its
// /// primary PO and Shipping contacts, and its shipping destinations with
// /// consignee and port. The PO card's Destination dropdown offers the same
// /// destinations. Shown on the Add PO page; the buyer itself comes from the
// /// order and isn't chosen here.
// class BuyerPoContactsCard extends StatelessWidget {
//   final ClientOrderContext? orderContext;
//   final bool loading;
//   final String? error;
//   final VoidCallback? onRetry;

//   const BuyerPoContactsCard({
//     super.key,
//     this.orderContext,
//     this.loading = false,
//     this.error,
//     this.onRetry,
//   });

//   @override
//   Widget build(BuildContext context) {
//     final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;
//     return CollapsibleCard(
//       title: 'Buyer Contacts & Shipping',
//       child: Padding(
//         padding: EdgeInsets.fromLTRB(
//           isLaptop ? 12 : 16,
//           0,
//           isLaptop ? 12 : 16,
//           isLaptop ? 12 : 16,
//         ),
//         child: _body(isLaptop),
//       ),
//     );
//   }

//   Widget _body(bool isLaptop) {
//     if (loading) {
//       return const Padding(
//         padding: EdgeInsets.symmetric(vertical: 12),
//         child: Center(
//           child: SizedBox(
//             width: 20,
//             height: 20,
//             child: CircularProgressIndicator(strokeWidth: 2),
//           ),
//         ),
//       );
//     }
//     if (error != null) {
//       return Row(
//         children: [
//           Expanded(
//             child: Text(
//               'Could not load the buyer\'s contacts and destinations: $error',
//               style: const TextStyle(color: AppColors.statusAtRiskText),
//             ),
//           ),
//           if (onRetry != null)
//             TextButton(onPressed: onRetry, child: const Text('Retry')),
//         ],
//       );
//     }
//     final ctx = orderContext;
//     if (ctx == null) return const SizedBox.shrink();

//     final po = ctx.primaryContacts['PO'];
//     final shipping = ctx.primaryContacts['Shipping'];
//     final items = <Widget>[
//       _ContextItem(
//         label: 'Primary PO Contact',
//         value: BuyerOrderContextPanel._contact(po),
//         hint: BuyerOrderContextPanel._contactReach(po),
//         isLaptop: isLaptop,
//       ),
//       _ContextItem(
//         label: 'Primary Shipping Contact',
//         value: BuyerOrderContextPanel._contact(shipping),
//         hint: BuyerOrderContextPanel._contactReach(shipping),
//         isLaptop: isLaptop,
//       ),
//       if (ctx.shippingDestinations.isEmpty)
//         _ContextItem(
//           label: 'Shipping Destinations',
//           value: 'Not set',
//           hint: 'Add them in Buyer master before adding POs',
//           valueColor: AppColors.statusAtRiskText,
//           isLaptop: isLaptop,
//         ),
//       for (final d in ctx.shippingDestinations)
//         _ContextItem(
//           label: d.destinationName.trim().isEmpty
//               ? 'Destination: ${d.destinationCountry}'
//               : 'Destination: ${d.destinationCountry} (${d.destinationName})',
//           value: d.consignee.trim().isEmpty
//               ? 'Consignee not set'
//               : 'Consignee: ${d.consignee}',
//           hint: [
//             if (d.portOrigin.trim().isNotEmpty) 'From ${d.portOrigin}',
//             if (d.portDestination.trim().isNotEmpty) 'to ${d.portDestination}',
//           ].join(' '),
//           isLaptop: isLaptop,
//         ),
//     ];

//     return LayoutBuilder(
//       builder: (context, constraints) {
//         final columns = constraints.maxWidth >= 1100
//             ? 4
//             : constraints.maxWidth >= 640
//             ? 2
//             : 1;
//         final gap = isLaptop ? 12.0 : 20.0;
//         final width = (constraints.maxWidth - gap * (columns - 1)) / columns;
//         return Wrap(
//           spacing: gap,
//           runSpacing: isLaptop ? 12 : 16,
//           children: [
//             for (final item in items) SizedBox(width: width, child: item),
//           ],
//         );
//       },
//     );
//   }
// }

// /// The warning shown on Repeat Order and Convert Costing when the buyer the
// /// order comes from may not be booked against (not Active, or its setup is
// /// incomplete). The page disables saving while it shows: the backend would
// /// refuse the order with 422 buyer_not_selectable.
// class BuyerNotBookableBanner extends StatelessWidget {
//   final String buyerName;
//   final String statusLabel;

//   const BuyerNotBookableBanner({
//     super.key,
//     required this.buyerName,
//     this.statusLabel = '',
//   });

//   @override
//   Widget build(BuildContext context) {
//     final state = statusLabel.isEmpty || statusLabel == 'Active'
//         ? 'is not set up yet'
//         : 'is $statusLabel';
//     return Container(
//       width: double.infinity,
//       padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
//       decoration: BoxDecoration(
//         color: AppColors.statusCriticalBg,
//         borderRadius: BorderRadius.circular(6),
//       ),
//       child: Text(
//         'Buyer $buyerName $state, so no order can be booked for it. '
//         'Activate it (with its minimum setup) in Buyer master first.',
//         style: const TextStyle(color: AppColors.statusCriticalText),
//       ),
//     );
//   }
// }

// class _ContextItem extends StatelessWidget {
//   final String label;
//   final String value;
//   final String? hint;
//   final Color? valueColor;
//   final bool isLaptop;

//   const _ContextItem({
//     required this.label,
//     required this.value,
//     this.hint,
//     this.valueColor,
//     required this.isLaptop,
//   });

//   @override
//   Widget build(BuildContext context) {
//     return Column(
//       crossAxisAlignment: CrossAxisAlignment.start,
//       mainAxisSize: MainAxisSize.min,
//       children: [
//         SelectableOverflowText(
//           label,
//           style: TextStyle(
//             fontSize: isLaptop ? 12 : 14,
//             height: 1.2,
//             color: const Color(0xFF666666),
//           ),
//         ),
//         SizedBox(height: isLaptop ? 4 : 6),
//         SelectableOverflowText(
//           value,
//           style: TextStyle(
//             fontWeight: FontWeight.w600,
//             fontSize: isLaptop ? 12 : 16,
//             height: 1.2,
//             color: valueColor ?? AppColors.textPrimary,
//           ),
//         ),
//         if (hint != null && hint!.trim().isNotEmpty) ...[
//           const SizedBox(height: 2),
//           SelectableOverflowText(
//             hint!,
//             style: TextStyle(
//               fontSize: isLaptop ? 11 : 12,
//               height: 1.2,
//               color: AppColors.textSecondary,
//             ),
//           ),
//         ],
//       ],
//     );
//   }
// }
