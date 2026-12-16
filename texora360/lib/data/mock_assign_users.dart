import '../models/assign_user_model.dart';

const List<AssignUser> mockAssignUsers = [
  AssignUser(name: 'MD.Raihan Mia', role: 'Audit', selected: true, access: AssignAccessLevel.canView),
  AssignUser(name: 'Aisha Siddiqui', role: 'Finance'),
  AssignUser(name: 'Jamal Khan', role: 'Marketing', selected: true, access: AssignAccessLevel.canEdit),
  AssignUser(name: 'Sara Patel', role: 'Design'),
  AssignUser(name: 'Omar Farooq', role: 'Development'),
  AssignUser(name: 'Nia Rahman', role: 'HR'),
];
