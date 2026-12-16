import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:texora360/model/role_permission/access_group_model.dart';
import 'package:texora360/pages/dev/role permission/access_group/access_group_page.dart';
import 'package:texora360/services/fetchapi.dart';

const _roles = [
  AccessGroupRole(id: 5, name: 'Merchandiser'),
  AccessGroupRole(id: 6, name: 'IE'),
];
const _buyers = [
  AccessGroupBuyer(id: 1, buyerName: 'Alpha', buyerCode: 'BY-0001'),
  AccessGroupBuyer(id: 2, buyerName: 'Bravo', buyerCode: 'BY-0002'),
];
const _factories = [
  AccessGroupFactory(id: 11, fullName: 'Alpha Knit', shortName: 'AK'),
  AccessGroupFactory(id: 12, fullName: 'Beta Wovens', shortName: 'BW'),
];
const _otherGroup = AccessGroup(
  id: 9,
  groupCode: 'GID-0009',
  name: 'Other',
  memberRoleId: 5,
  buyerIds: [2],
  factoryIds: [12],
);

Map<String, Object?> _groupJson({
  int id = 3,
  String name = 'Team A',
  List<int> buyerIds = const [1],
  List<int> factoryIds = const [],
  List<Map<String, Object?>> members = const [],
  bool isActive = true,
}) => {
  'id': id,
  'groupCode': 'GID-000$id',
  'name': name,
  'description': '',
  'memberRoleId': 5,
  'memberRoleName': 'Merchandiser',
  'isActive': isActive,
  'buyerIds': buyerIds,
  'factoryIds': factoryIds,
  'members': members,
  'version': 1,
};

/// Opens the dialog on a big enough screen and records what it pops.
Future<List<AccessGroup?>> _open(
  WidgetTester tester,
  FetchApi api, {
  AccessGroup? group,
}) async {
  tester.view.physicalSize = const Size(2000, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final popped = <AccessGroup?>[];
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              popped.add(
                await showDialog<AccessGroup>(
                  context: context,
                  builder: (_) => AccessGroupEditorDialog(
                    api: api,
                    group: group,
                    roles: _roles,
                    buyers: _buyers,
                    factories: _factories,
                    allGroups: const [_otherGroup],
                  ),
                ),
              );
            },
            child: const Text('open'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  return popped;
}

void main() {
  setUpAll(() {
    dotenv.testLoad(fileInput: 'API_BASE_URL=http://test.local/api/v0.1');
  });
  setUp(() => SharedPreferences.setMockInitialValues({'auth_role': 'ADMIN'}));

  test('AccessGroup and MyAccess parse the backend shapes', () {
    final g = AccessGroup.fromJson(
      _groupJson(
        factoryIds: [11],
        members: [
          {'id': 7, 'name': 'Mina', 'email': 'mina@x.com'},
        ],
      ),
    );
    expect(g.groupCode, 'GID-0003');
    expect(g.memberRoleName, 'Merchandiser');
    expect(g.buyerIds, [1]);
    expect(g.factoryIds, [11]);
    expect(g.memberIds, [7]);

    final options = AccessGroupOptions.fromJson({
      'factories': [
        {'id': 11, 'fullName': 'Alpha Knit', 'shortName': 'AK'},
      ],
    });
    expect(options.factories.single.label, 'Alpha Knit');
    expect(options.factories.single.shortName, 'AK');

    final access = MyAccess.fromJson({
      'level': 'partial',
      'role': 'Merchandiser',
      'groups': [
        {'id': 3, 'groupCode': 'GID-0003', 'name': 'Team A'},
      ],
      'buyersRestricted': true,
      'buyerIds': [1],
      'factoriesRestricted': false,
      'factoryIds': [],
    });
    expect(access.isPartial, isTrue);
    expect(access.allowsBuyer(1), isTrue);
    expect(access.allowsBuyer(2), isFalse);
    expect(access.allowsFactory(99), isTrue, reason: 'not limited by factory');
    expect(const MyAccess().allowsBuyer(2), isTrue, reason: 'a head');

    final byFactory = MyAccess.fromJson({
      'level': 'partial',
      'factoriesRestricted': true,
      'factoryIds': [11],
    });
    expect(byFactory.allowsFactory(11), isTrue);
    expect(byFactory.allowsFactory(12), isFalse);
    expect(byFactory.allowsBuyer(2), isTrue, reason: 'not limited by buyer');
  });

  testWidgets('create: role first, then its members, buyers and factories', (
    tester,
  ) async {
    final requests = <http.Request>[];
    final api = FetchApi(
      client: MockClient((req) async {
        requests.add(req);
        final path = req.url.path.replaceFirst('/api/v0.1', '');
        return switch ((req.method, path)) {
          ('GET', '/access-groups/options') => http.Response(
            jsonEncode({
              'roles': [],
              'buyers': [],
              'users': [
                {
                  'id': 7,
                  'name': 'Mina',
                  'email': 'mina@x.com',
                  'role': 'Merchandiser',
                },
              ],
            }),
            200,
          ),
          ('POST', '/access-groups') => http.Response(
            jsonEncode(
              _groupJson(
                members: [
                  {'id': 7, 'name': 'Mina', 'email': 'mina@x.com'},
                ],
              ),
            ),
            201,
          ),
          _ => http.Response('{"error":"unexpected"}', 404),
        };
      }),
    );
    final popped = await _open(tester, api);

    expect(find.text('Pick a role first'), findsOneWidget);
    // A buyer or factory already in another group says so.
    expect(find.textContaining('also in GID-0009'), findsNWidgets(2));
    expect(find.text('4. Factories'), findsOneWidget);

    await tester.tap(find.text('1. Role'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Merchandiser').last);
    await tester.pumpAndSettle();
    expect(
      requests.last.url.queryParameters['roleId'],
      '5',
      reason: 'the members list is the chosen role\'s users',
    );
    expect(find.text('Mina'), findsOneWidget);

    await tester.enterText(
      find.widgetWithText(TextField, 'Group name'),
      'Team A',
    );
    await tester.tap(find.text('Mina'));
    await tester.pump();
    expect(
      find.textContaining('this group does not limit its members'),
      findsOneWidget,
    );
    await tester.tap(find.text('Alpha'));
    await tester.pump();
    expect(
      find.text('Members see only 1 buyer, at every factory.'),
      findsOneWidget,
    );
    await tester.tap(find.text('Alpha Knit'));
    await tester.pump();
    expect(
      find.text(
        'Members see only records of 1 buyer at 1 factory (both must match).',
      ),
      findsOneWidget,
    );

    await tester.tap(find.text('Create'));
    await tester.pumpAndSettle();

    final post = requests.singleWhere((r) => r.method == 'POST');
    expect(jsonDecode(post.body), {
      'name': 'Team A',
      'description': '',
      'memberRoleId': 5,
      'buyerIds': [1],
      'factoryIds': [11],
      'memberIds': [7],
    });
    expect(popped.single?.groupCode, 'GID-0003');
  });

  testWidgets('edit: role is fixed and only what changed is sent', (
    tester,
  ) async {
    final requests = <http.Request>[];
    final api = FetchApi(
      client: MockClient((req) async {
        requests.add(req);
        final path = req.url.path.replaceFirst('/api/v0.1', '');
        return switch ((req.method, path)) {
          ('GET', '/access-groups/options') => http.Response(
            jsonEncode({
              'users': [
                {'id': 7, 'name': 'Mina', 'email': 'mina@x.com'},
              ],
            }),
            200,
          ),
          ('PUT', '/access-groups/3/buyers') => http.Response(
            jsonEncode(
              _groupJson(
                buyerIds: [1, 2],
                members: [
                  {'id': 7, 'name': 'Mina', 'email': 'mina@x.com'},
                ],
              ),
            ),
            200,
          ),
          ('PUT', '/access-groups/3/factories') => http.Response(
            jsonEncode(
              _groupJson(
                buyerIds: [1, 2],
                factoryIds: [12],
                members: [
                  {'id': 7, 'name': 'Mina', 'email': 'mina@x.com'},
                ],
              ),
            ),
            200,
          ),
          _ => http.Response('{"error":"unexpected"}', 404),
        };
      }),
    );
    final group = AccessGroup.fromJson(
      _groupJson(
        members: [
          {'id': 7, 'name': 'Mina', 'email': 'mina@x.com'},
        ],
      ),
    );
    final popped = await _open(tester, api, group: group);

    expect(find.text('Edit GID-0003'), findsOneWidget);
    expect(find.text('A group keeps its role'), findsOneWidget);

    await tester.tap(find.text('Bravo'));
    await tester.tap(find.text('Beta Wovens'));
    await tester.pump();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    final writes = requests.where((r) => r.method != 'GET').toList();
    expect(writes, hasLength(2), reason: 'name, active and members unchanged');
    expect(writes[0].url.path, endsWith('/access-groups/3/buyers'));
    expect(jsonDecode(writes[0].body), {
      'buyerIds': [1, 2],
    });
    expect(writes[1].url.path, endsWith('/access-groups/3/factories'));
    expect(jsonDecode(writes[1].body), {
      'factoryIds': [12],
    });
    expect(popped.single?.buyerIds, [1, 2]);
    expect(popped.single?.factoryIds, [12]);
  });

  testWidgets('a refused save shows the server message and stays open', (
    tester,
  ) async {
    final api = FetchApi(
      client: MockClient((req) async {
        final path = req.url.path.replaceFirst('/api/v0.1', '');
        if (req.method == 'GET' && path == '/access-groups/options') {
          return http.Response(jsonEncode({'users': []}), 200);
        }
        return http.Response(
          jsonEncode({
            'error': {
              'code': 'invalid',
              'message': 'a access group named "Team A" already exists',
            },
          }),
          422,
        );
      }),
    );
    final popped = await _open(tester, api);
    await tester.tap(find.text('1. Role'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('IE').last);
    await tester.pumpAndSettle();
    expect(find.text('No users have the IE role'), findsOneWidget);

    await tester.enterText(
      find.widgetWithText(TextField, 'Group name'),
      'Team A',
    );
    await tester.tap(find.text('Create'));
    await tester.pumpAndSettle();

    expect(find.textContaining('already exists'), findsOneWidget);
    expect(find.text('New Access Group'), findsOneWidget);
    expect(popped, isEmpty);
  });
}
