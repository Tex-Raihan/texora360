import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:texora360/models/item_detail_comment_model.dart';
import 'package:texora360/widgets/item_detail_comments_widget.dart';

/// A thread two levels deep: Esrat's comment, Riyad's reply to it, and
/// Mahin's reply to that.
List<CommentEntry> _thread() => const [
  CommentEntry(
    id: 4,
    authorName: 'System',
    authorRole: '',
    ticketRef: '',
    text: 'Changed Price from 1.78 to 1.80',
    timeAgo: 'just now',
    entityType: 'item',
    entityId: 9,
    action: 'update',
  ),
  CommentEntry(
    id: 1,
    authorName: 'Esrat',
    authorRole: '',
    ticketRef: '',
    text: 'Please check the FOB',
    timeAgo: '1 hour ago',
    entityType: 'costsheet',
    entityId: 9,
    replies: [
      CommentEntry(
        id: 2,
        parentId: 1,
        threadId: 1,
        authorName: 'Riyad',
        authorRole: '',
        ticketRef: '',
        text: 'Done',
        timeAgo: '30 minutes ago',
        entityType: 'costsheet',
        entityId: 9,
        replies: [
          CommentEntry(
            id: 3,
            parentId: 2,
            threadId: 1,
            authorName: 'Mahin',
            authorRole: '',
            ticketRef: '',
            text: 'Thanks',
            timeAgo: 'just now',
            entityType: 'costsheet',
            entityId: 9,
          ),
        ],
      ),
    ],
  ),
];

/// What the pane sent: the text, and the id it replied to (null: a new
/// comment).
typedef _Sent = ({String text, int? replyTo});

Future<List<_Sent>> _pump(
  WidgetTester tester, {
  bool canComment = true,
  CommentEntry? initialReplyTo,
}) async {
  tester.view.physicalSize = const Size(1200, 1000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  final sent = <_Sent>[];
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: CommentsPaneDialog(
          initialReplyTo: initialReplyTo,
          source: CommentThreadSource(
            load: () async => _thread(),
            canComment: canComment,
            send: (text, replyTo) async =>
                sent.add((text: text, replyTo: replyTo?.id)),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return sent;
}

Finder _hint(String text) => find.byWidgetPredicate(
  (w) => w is TextField && w.decoration?.hintText == text,
);

void main() {
  testWidgets('Reply on the top level and first level only', (tester) async {
    await _pump(tester);
    expect(find.textContaining('Changed Price'), findsNothing);
    // Esrat's comment and Riyad's reply have Reply; Mahin's (second
    // level) doesn't.
    expect(find.text('Reply'), findsNWidgets(2));
    expect(_hint('Add your comment...'), findsOneWidget);
    expect(find.textContaining('Reply to'), findsNothing);
  });

  testWidgets('Reply opens a box under the comment and replies to it', (
    tester,
  ) async {
    final sent = await _pump(tester);

    await tester.tap(find.text('Reply').last); // Riyad's reply
    await tester.pumpAndSettle();
    expect(_hint('Reply to Riyad...'), findsOneWidget);
    // The box sits below the second-level reply.
    expect(
      tester.getTopLeft(_hint('Reply to Riyad...')).dy,
      greaterThan(tester.getTopLeft(find.text('Thanks')).dy),
    );

    await tester.enterText(_hint('Reply to Riyad...'), 'Great');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(sent, [(text: 'Great', replyTo: 2)]);
    expect(_hint('Reply to Riyad...'), findsNothing, reason: 'closes once sent');

    // Tapping Reply again on the same comment closes the box.
    await tester.tap(find.text('Reply').first); // Esrat's comment
    await tester.pumpAndSettle();
    expect(_hint('Reply to Esrat...'), findsOneWidget);
    await tester.tap(find.text('Reply').first);
    await tester.pumpAndSettle();
    expect(_hint('Reply to Esrat...'), findsNothing);
  });

  testWidgets('the bottom box posts a new comment', (tester) async {
    final sent = await _pump(tester);
    await tester.enterText(_hint('Add your comment...'), 'New topic');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(sent, [(text: 'New topic', replyTo: null)]);
  });

  testWidgets('opening on a second-level reply answers its parent', (
    tester,
  ) async {
    await _pump(tester, initialReplyTo: _thread()[1].replies[0].replies[0]);
    expect(_hint('Reply to Riyad...'), findsOneWidget);
  });

  testWidgets('no bottom box when the source takes no new comments', (
    tester,
  ) async {
    await _pump(tester, canComment: false);
    expect(_hint('Add your comment...'), findsNothing);
    expect(find.text('Reply'), findsNWidgets(2));
  });
}
