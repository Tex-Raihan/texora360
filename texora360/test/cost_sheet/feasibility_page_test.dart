import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:texora360/model/efficiency/efficiency_other.dart';
import 'package:texora360/pages/dev/cost_sheet/feasibility_page.dart';
import 'package:texora360/providers/app_state_provider.dart';
import 'package:texora360/providers/notifications_provider.dart';
import 'package:texora360/services/fetchapi.dart';

Future<void> _loadRealFonts() async {
  final dir =
      '${Platform.environment['FLUTTER_ROOT'] ?? '/Users/allan/Documents/flutter'}'
      '/bin/cache/artifacts/material_fonts';
  Future<ByteData> font(String file) async =>
      ByteData.sublistView(await File('$dir/$file').readAsBytes());
  final regular = font('Roboto-Regular.ttf');
  final medium = font('Roboto-Medium.ttf');
  final bold = font('Roboto-Bold.ttf');
  for (final (family, data) in [
    ('Roboto', [regular, medium, bold]),
    ('Inter_regular', [regular]),
    ('Inter_500', [medium]),
    ('Inter_600', [medium]),
    ('Inter_700', [bold]),
  ]) {
    final loader = FontLoader(family);
    for (final d in data) {
      loader.addFont(d);
    }
    await loader.load();
  }
}

final Map<String, dynamic> _orderCostSheet = {
  'orderBook': {
    'id': 7,
    'buyerName': 'H&M',
    'styleNum': 'G26-585',
    'factory': 'Unit-2',
    'planedLine': 3,
    'fob': 6.4,
    'smv': 0,
    'cm': 0,
    'department': 'Men',
    'productCategory': 'T-Shirt',
  },
  'purchaseOrders': [
    {
      'id': 1,
      'orderBookId': 7,
      'matrix': [
        {'colour': 'Red', 'size': 'M', 'qty': 100, 'orderQty': 15000},
      ],
    },
  ],
  'costSheet': {
    'id': 3,
    'season': 'SS26',
    'pack': 2,
    'qty': 15000,
    'financials': {'cm': 1.1},
    'itemSets': [
      {'id': 1, 'setSMV': 7.5, 'setMC': 22},
      {'id': 2, 'setSMV': 5, 'setMC': 16},
      {'id': 3, 'setSMV': 99, 'setMC': 99, 'revision': true},
    ],
    'items': [],
  },
};

final List<Map<String, dynamic>> _efficiencies = [
  {
    'id': 1, 'minSMV': 0, 'maxSMV': 10,
    'firstDay': 40, 'secondDay': 50, 'thirdDay': 55, 'fourthDay': 60, 'fifthDay': 65,
    'sixthDay': 70, 'seventhDay': 70, 'eightthDay': 75, 'ninethDay': 75, 'tenthDay': 80,
  },
  {
    'id': 2, 'minSMV': 10.01, 'maxSMV': 40,
    'firstDay': 30, 'secondDay': 40, 'thirdDay': 45, 'fourthDay': 50, 'fifthDay': 55,
    'sixthDay': 60, 'seventhDay': 60, 'eightthDay': 65, 'ninethDay': 65, 'tenthDay': 70,
  },
];

/// Rows GET /efficiency-other returns; set per test.
List<Map<String, dynamic>> _efficiencyOtherRows = [];

FetchApi _fakeApi() => FetchApi(
      client: MockClient((req) async {
        final path = req.url.path;
        if (path.endsWith('/cost-sheets/order-book/7')) {
          return http.Response(jsonEncode(_orderCostSheet), 200);
        }
        if (path.endsWith('/efficiencies')) {
          return http.Response(jsonEncode(_efficiencies), 200);
        }
        if (path.endsWith('/efficiency-other')) {
          return http.Response(jsonEncode(_efficiencyOtherRows), 200);
        }
        return http.Response('{"error":"not found"}', 404);
      }),
    );

Future<void> _pump(WidgetTester tester, {int? orderBookId, Size size = const Size(1600, 1000)}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MultiProvider(
    providers: [
      ChangeNotifierProvider(create: (_) => AppStateProvider()),
      ChangeNotifierProvider(create: (_) => NotificationsProvider()),
    ],
    child: MaterialApp.router(
      routerConfig: GoRouter(initialLocation: '/f', routes: [
        GoRoute(
          path: '/f',
          builder: (_, _) => FeasibilityPage(orderBookId: orderBookId, fetchApi: _fakeApi()),
        ),
      ]),
    ),
  ));
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(_loadRealFonts);
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    dotenv.testLoad(fileInput: 'API_BASE_URL=http://test.local/api/v0.1');
    GoogleFonts.config.allowRuntimeFetching = false;
    _efficiencyOtherRows = [
      const EfficiencyOther(
        id: 1,
        dollarRate: 110,
        prodCostMachinePerMonth: 900000,
        workDayMonth: 26,
        workHrsDay: 10,
      ).toJson(),
    ];
  });

  testWidgets('Production & Costing values match v1 formulas', (tester) async {
    await _pump(tester, orderBookId: 7);
    expect(tester.takeException(), isNull);

    for (final value in [
      '30000', '38.00', '9.50', '12.50', '52.22%', '119.06', '1191',
      '26.00', '900000.00', '34615.38', '57.69', '0.52', '1315384.44',
      '1.80', '2367691.99', '27.00', '35511932.88', '1183.73',
      '\$10.76', '\$1.34', // The sheet's CM of 1.10 is per pack of 2.
      '\$0.55', '\$-0.79',
    ]) {
      expect(find.text(value), findsWidgets, reason: value);
    }
    // Line (Budget) from the cost sheet's planned line, after Profit & Loss
    expect(find.text('Line (Budget)'), findsOneWidget);
    final pl = tester.getTopLeft(find.text('Anticipated Profit & Loss per pc'));
    final line = tester.getTopLeft(find.text('Line (Budget)'));
    expect(line.dy, greaterThan(pl.dy));
    // Info box removed for v2
    expect(find.text('Dollar Conversion Rate'), findsNothing);
    expect(find.text('Anticipated Set-up day/Line'), findsNothing);
    // No warning banners when everything is configured
    expect(find.textContaining('not set'), findsNothing);
    expect(find.textContaining('No efficiency row covers'), findsNothing);
  });

  testWidgets('Learning efficiency rows and total match v1', (tester) async {
    await _pump(tester, orderBookId: 7);
    // Day 1: 684 pcs, set-up loss 4.25 h, utilized 5.75 h
    expect(find.text('684.00'), findsOneWidget);
    expect(find.text('4.25'), findsOneWidget);
    expect(find.text('5.75'), findsOneWidget);
    // Day 8 utilized 12.45 h > 10 → set-up loss shown as 0.00
    expect(find.text('12.45'), findsOneWidget);
    expect(find.text('0.00'), findsWidgets);
    // Last day is capped at the remaining plan-line qty
    expect(find.text('766.00'), findsOneWidget);
    // Total: 9 days, avg eff 52.22, 10000 pcs, set-up 11.97 (days ≤ 10 h), utilized 83.99
    expect(find.text('9.00'), findsWidgets);
    expect(find.text('10000.00'), findsOneWidget);
    expect(find.text('11.97'), findsOneWidget);
    expect(find.text('83.99'), findsOneWidget);
  });

  testWidgets('Missing Other Data shows a notice', (tester) async {
    _efficiencyOtherRows = [];
    await _pump(tester, orderBookId: 7);
    expect(find.textContaining('not set'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Without an order id the page asks to open from a cost sheet', (tester) async {
    await _pump(tester);
    expect(find.textContaining('Open the Feasibility report from a cost sheet'), findsOneWidget);
  });

  for (final size in const [Size(1440, 900), Size(1100, 800), Size(390, 844)]) {
    testWidgets('renders without overflow at $size', (tester) async {
      await _pump(tester, orderBookId: 7, size: size);
      expect(tester.takeException(), isNull);
    });
  }
}
