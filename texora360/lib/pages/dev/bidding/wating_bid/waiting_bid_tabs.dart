import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:texora360/utility/responsive.dart';

import '../../../../widgets/buttons.dart';

/// The two lists of Waiting Price Bidding.
enum WaitingBidTab { draft, schedule }

/// The top-bar switch of Waiting Price Bidding: the open list is the black
/// button, the other one is the light button that opens it.
class WaitingBidTabs extends StatelessWidget {
  final WaitingBidTab selected;

  const WaitingBidTabs({super.key, required this.selected});

  static const draftRoute = '/dev/waiting-price-bidding/draft-list';
  static const scheduleRoute = '/dev/waiting-price-bidding/schedule-list';

  @override
  Widget build(BuildContext context) {
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;
    final fontSize = isLaptop ? 12.0 : 16.0;
    final height = isLaptop ? 37.0 : 46.0;
    final radius = isLaptop ? 4.0 : 6.0;
    final padding = EdgeInsets.symmetric(horizontal: isLaptop ? 12 : 20);

    Widget tab(WaitingBidTab tab, String label, String route) {
      if (tab == selected) {
        return PrimaryButton(
          label: label,
          height: height,
          borderRadius: radius,
          padding: padding,
          fontSize: fontSize,
          fontWeight: FontWeight.w500,
          expandForText: true,
          onPressed: () {},
        );
      }
      return SecondaryButton(
        label: label,
        height: height,
        borderRadius: radius,
        padding: padding,
        fontSize: fontSize,
        fontWeight: FontWeight.w500,
        expandForText: true,
        onPressed: () => context.go(route),
      );
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        tab(WaitingBidTab.draft, 'Draft List', draftRoute),
        const SizedBox(width: 10),
        tab(WaitingBidTab.schedule, 'Bid Schedule List', scheduleRoute),
      ],
    );
  }
}
