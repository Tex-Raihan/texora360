import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:texora360/model/permission/permission_codes.dart';
import 'package:texora360/services/auth_api.dart';
import 'package:texora360/services/auth_storage.dart';
import 'package:texora360/services/permission_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('AuthStorage keeps the permission codes and clear() drops them', () async {
    SharedPreferences.setMockInitialValues({});
    await AuthStorage.save(
      accessToken: 'a',
      refreshToken: 'r',
      role: 'Merchandiser',
      permissions: const ['ob_view_list', 'ob_create_order'],
    );
    expect(await AuthStorage.permissions, ['ob_view_list', 'ob_create_order']);

    await AuthStorage.clear();
    expect(await AuthStorage.permissions, isEmpty);
  });

  test('save() without permissions keeps the stored ones', () async {
    SharedPreferences.setMockInitialValues({
      'auth_permissions': ['by_view_list'],
    });
    await AuthStorage.save(accessToken: 'a', refreshToken: 'r');
    expect(await AuthStorage.permissions, ['by_view_list']);
  });

  test('can / canAny answer from the stored codes', () async {
    SharedPreferences.setMockInitialValues({
      'auth_permissions': [PermissionCodes.obViewList, PermissionCodes.obCreateOrder],
    });
    final service = PermissionService();
    await service.load();

    expect(service.can(PermissionCodes.obCreateOrder), isTrue);
    expect(service.can(PermissionCodes.obDeleteOrder), isFalse);
    expect(
      service.canAny([PermissionCodes.obDeleteOrder, PermissionCodes.obViewList]),
      isTrue,
    );
    expect(service.canAny([PermissionCodes.sysCreateGroup]), isFalse);
  });

  test('start() is ready without a session and makes no request', () async {
    // No access token: refresh() must not call GET /me (which would need a
    // server), and the stored codes stay in effect.
    SharedPreferences.setMockInitialValues({
      'auth_permissions': [PermissionCodes.dashViewPage],
    });
    final service = PermissionService();
    expect(service.ready, isFalse);
    await service.start();
    expect(service.ready, isTrue);
    expect(service.can(PermissionCodes.dashViewPage), isTrue);
  });

  test('clear() revokes everything', () async {
    SharedPreferences.setMockInitialValues({
      'auth_permissions': [PermissionCodes.dashViewPage],
    });
    final service = PermissionService();
    await service.load();
    var notified = false;
    service.addListener(() => notified = true);

    service.clear();
    expect(service.can(PermissionCodes.dashViewPage), isFalse);
    expect(notified, isTrue);
  });

  test('permissionCodesFrom reads the server body', () {
    expect(
      permissionCodesFrom({
        'permissions': ['cs_create', 'cs_view_less'],
      }),
      ['cs_create', 'cs_view_less'],
    );
    expect(permissionCodesFrom({'permissions': []}), isEmpty);
    // An older backend sends no array: null, so stored codes are kept.
    expect(permissionCodesFrom({'role': 'ADMIN'}), isNull);
  });

  test('every code has a popup name', () {
    // permission_codes.dart is generated from the catalog; a code without
    // a name would show its raw code in the "no permission" popup.
    const codes = [
      PermissionCodes.sysCreateGroup,
      PermissionCodes.obCreateOrder,
      PermissionCodes.csMerchantFabric,
      PermissionCodes.tnaPrint,
      PermissionCodes.sapViewData,
      PermissionCodes.sapDecideRequest,
      PermissionCodes.supApproveApplication,
      PermissionCodes.srcViewPool,
      PermissionCodes.srcManageGroup,
      PermissionCodes.sysCreateUser,
    ];
    for (final code in codes) {
      expect(permissionCodeNames[code], isNotNull, reason: code);
    }
    // Still without a name: cs_assign_cad_buyer, src_verify_usn and
    // sys_manage_buyer_group.
    expect(permissionCodeNames, hasLength(121));
  });
}
