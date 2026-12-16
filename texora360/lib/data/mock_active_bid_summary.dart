import 'package:flutter/material.dart';

import '../models/active_bid_summary_model.dart';
import '../models/price_trend_series_model.dart';

// Preview values until the active bid details API is connected.
const mockActiveBidSummary = ActiveBidSummary(
  totalBudgetedValue: r'$103,425.70',
  averageBudgetedPrice: r'$2.260',
  totalRequiredQuantity: '48,402.5',
  itemName: 'Woven Interlining',
  selectedUsnCount: 10,
  source: 'Non-Nominated',
  targetPrice: r'$1.22',
  timelineDays: 6,
  invitedSupplierCount: 15,
  bidsReceived: 10,
  deadline: '02 Aug, 2026',
);

const mockActiveBidTrendLabels = [
  '01 Aug',
  '02 Aug',
  '03 Aug',
  '04 Aug',
  '05 Aug',
  '06 Aug',
];

const mockActiveBidTrends = [
  PriceTrendSeries(
    label: 'Etasia Interlinings Ltd.',
    color: Color(0xFF8B7CFF),
    values: [
      3.35,
      3.7,
      2.45,
      3.85,
      3.05,
      3.9,
      2.35,
      2.7,
      2.35,
      2.05,
      2.65,
      3.45,
    ],
  ),
  PriceTrendSeries(
    label: 'Global Fabrics Co.',
    color: Color(0xFFFF8484),
    values: [2.35, 2.8, 3.3, 3.55, 3.75, 2.1, 3.75, 2, 2.8, 3.4, 2.25, 3.8],
  ),
  PriceTrendSeries(
    label: 'Textile Innovations Inc.',
    color: Color(0xFF4FD7F8),
    values: [2.1, 2.35, 2.9, 1.8, 2.3, 2, 2.6, 1.9, 2.35, 3.85, 3.1, 3.5],
  ),
  PriceTrendSeries(
    label: 'Threadworks Ltd.',
    color: Color(0xFFFFA15B),
    values: [
      3.8,
      3.25,
      3.75,
      3.6,
      2.8,
      2.85,
      3.65,
      2.85,
      3.8,
      3.65,
      2.45,
      2.55,
    ],
  ),
  PriceTrendSeries(
    label: 'Sustainable Textiles Co.',
    color: Color(0xFF6680FF),
    values: [2.5, 2.8, 2.65, 3.95, 2.65, 4, 2.75, 3.75, 2.3, 2.15, 2.45, 3.95],
  ),
];

const mockActiveBidInsights = [
  ActiveBidInsight(
    label: 'Target Price',
    iconAsset: 'assets/icons/Target Price.png',
    value: r'$2.00',
    valueColor: 0xFF2084FF,
  ),
  ActiveBidInsight(
    label: 'Best Bid',
    detail: 'Etasia Interlinings Ltd.',
    iconAsset: 'assets/icons/Best Bid.png',
    value: r'$2.05',
    valueColor: 0xFF22BB33,
  ),
  ActiveBidInsight(
    label: 'Average Bid (Latest)',
    iconAsset: 'assets/icons/Average Bid (Latest).png',
    value: r'$2.22',
  ),
  ActiveBidInsight(
    label: 'Total Bids Received',
    iconAsset: 'assets/icons/Total Bids Received.png',
    value: '10 Suppliers',
  ),
  ActiveBidInsight(
    label: 'Manual Added',
    iconAsset: 'assets/icons/Total Bids Received.png',
    value: '3 Suppliers',
  ),
  ActiveBidInsight(
    label: 'Bidding Deadline',
    detail: '06 Aug, 2026 11:45 AM',
    iconAsset: 'assets/icons/Bidding Deadline.png',
  ),
  ActiveBidInsight(
    label: 'Last Updated',
    detail: '01 Aug, 2026 11:45 AM',
    iconAsset: 'assets/icons/Last Updated.png',
  ),
];
