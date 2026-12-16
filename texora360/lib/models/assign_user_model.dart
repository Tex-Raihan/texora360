/// Access level granted to a selected user in [AssignUsersDialog].
enum AssignAccessLevel { canView, canEdit }

extension AssignAccessLevelX on AssignAccessLevel {
  String get label => switch (this) {
        AssignAccessLevel.canView => 'Can View',
        AssignAccessLevel.canEdit => 'Can Edit',
      };
}

/// One selectable row in the "Assign Users" popup: a process/team member
/// with their role, whether they're currently checked, and — once checked —
/// what [access] level they're granted.
class AssignUser {
  final String name;
  final String role;
  final bool selected;
  final AssignAccessLevel access;

  const AssignUser({
    required this.name,
    required this.role,
    this.selected = false,
    this.access = AssignAccessLevel.canView,
  });

  AssignUser copyWith({bool? selected, AssignAccessLevel? access}) => AssignUser(
        name: name,
        role: role,
        selected: selected ?? this.selected,
        access: access ?? this.access,
      );
}
