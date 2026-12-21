import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spekooh/data/repositories/forum_repository.dart';
import 'package:spekooh/data/repositories/notifications_repository.dart';
import 'package:spekooh/screens/forum/forum_screen.dart';
import 'package:spekooh/widgets/notification_bell.dart';

import 'support/l10n_test_app.dart';

class _Repo extends MockNotificationsRepository {
  int unread = 0;
  int calls = 0;
  bool offline = false;

  @override
  Future<int> getUnreadCount() async {
    calls++;
    if (offline) throw Exception('offline');
    return unread;
  }
}

void main() {
  final counter = find.byKey(const Key('notificationBellCount'));

  Future<void> pumpBell(WidgetTester tester, _Repo repo, {VoidCallback? onTap}) async {
    await tester.pumpWidget(l10nTestApp(Scaffold(body: Center(child: NotificationBell(repository: repo, onTap: onTap)))));
    await tester.pumpAndSettle();
  }

  testWidgets('shows no counter when nothing is unread', (tester) async {
    await pumpBell(tester, _Repo());
    expect(counter, findsNothing);
    expect(find.bySemanticsLabel('Notifications'), findsOneWidget);
  });

  testWidgets('shows the unread count, capped at 9+', (tester) async {
    final repo = _Repo()..unread = 3;
    await pumpBell(tester, repo);
    expect(find.text('3'), findsOneWidget);
    expect(find.bySemanticsLabel('3 unread notifications'), findsOneWidget);

    repo.unread = 12;
    await tester.pump(NotificationBell.refreshInterval);
    await tester.pump();
    expect(find.text('9+'), findsOneWidget);
  });

  testWidgets('a notification arriving while Home is open appears by itself; going offline keeps it', (tester) async {
    final repo = _Repo();
    await pumpBell(tester, repo);
    repo.unread = 1;
    await tester.pump(NotificationBell.refreshInterval);
    await tester.pump();
    expect(find.text('1'), findsOneWidget);

    repo.offline = true;
    await tester.pump(NotificationBell.refreshInterval);
    await tester.pump();
    expect(find.text('1'), findsOneWidget);
  });

  testWidgets('clears after the notifications were read, and does not poll behind another screen', (tester) async {
    final repo = _Repo()..unread = 2;
    await pumpBell(tester, repo, onTap: () {
      tester.state<NavigatorState>(find.byType(Navigator)).push(MaterialPageRoute<void>(builder: (_) => const Text('list')));
    });
    await tester.tap(find.byType(NotificationBell));
    await tester.pumpAndSettle();
    final callsWhileAway = repo.calls;
    await tester.pump(NotificationBell.refreshInterval * 3);
    expect(repo.calls, callsWhileAway);

    repo.unread = 0;
    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await tester.pumpAndSettle();
    expect(counter, findsNothing);
  });

  testWidgets('stops in the background and checks again on return', (tester) async {
    final repo = _Repo();
    await pumpBell(tester, repo);
    for (final s in [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused]) {
      tester.binding.handleAppLifecycleStateChanged(s);
    }
    final before = repo.calls;
    await tester.pump(NotificationBell.refreshInterval * 3);
    expect(repo.calls, before);

    repo.unread = 4;
    for (final s in [AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed]) {
      tester.binding.handleAppLifecycleStateChanged(s);
    }
    await tester.pumpAndSettle();
    expect(find.text('4'), findsOneWidget);
  });

  testWidgets('a bell on a hidden tab stays quiet, and checks as soon as its tab is shown', (tester) async {
    final repo = _Repo()..unread = 2;
    Widget tabs(int index) => l10nTestApp(IndexedStack(index: index, children: [const SizedBox(), NotificationBell(repository: repo, onLight: true)]));
    await tester.pumpWidget(tabs(0));
    await tester.pump(NotificationBell.refreshInterval * 3);
    expect(repo.calls, 0);

    await tester.pumpWidget(tabs(1));
    await tester.pumpAndSettle();
    expect(repo.calls, 1);
    expect(find.text('2'), findsOneWidget);
  });

  testWidgets('the Forum bell shows the count and opens notifications; a guest gets no bell', (tester) async {
    final repo = _Repo()..unread = 5;
    var opened = 0;
    Widget forum(VoidCallback? open) => l10nTestApp(ForumScreen(key: UniqueKey(), repository: MockForumRepository(), notificationsRepository: repo, onOpenNotifications: open));
    await tester.pumpWidget(forum(() => opened++));
    await tester.pumpAndSettle();
    expect(find.text('5'), findsOneWidget);
    await tester.tap(find.byType(NotificationBell));
    expect(opened, 1);

    await tester.pumpWidget(forum(null));
    await tester.pumpAndSettle();
    expect(find.byType(NotificationBell), findsNothing);
  });
}
