import 'package:flutter/material.dart';

import '../../../models/item_detail_comment_model.dart';
import '../../../services/fetchapi.dart';
import '../../../widgets/conversation_popup.dart';

/// The Role List and User List top bars' chat icon: the conversation log of
/// user accounts created and role changes (GET /users/activities, which
/// needs "Can manage user accounts?"). Read-only — nothing to post or reply.
Future<void> showUserActivityLog(BuildContext context, FetchApi api) {
  return ConversationPopup.show(
    context,
    title: 'Conversation',
    seenKey: 'role_list_user_activity',
    source: CommentThreadSource(
      load: () => api.fetchUserAccountActivities(),
      canComment: false,
      canReply: false,
      send: (_, _) async => throw StateError('This log is read-only.'),
    ),
  );
}
