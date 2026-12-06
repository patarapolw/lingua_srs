import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/widgets/watch_while_shown.dart';
import 'package:provider/provider.dart';

class _Counter extends ChangeNotifier {
  int value = 0;

  void increment() {
    value++;
    notifyListeners();
  }
}

void main() {
  late _Counter counter;
  late int builds;

  Future<void> pumpHome(WidgetTester tester) async {
    counter = _Counter();
    builds = 0;
    await tester.pumpWidget(
      ChangeNotifierProvider<_Counter>.value(
        value: counter,
        child: MaterialApp(
          home: WatchWhileShown<_Counter>(
            builder: (context) {
              builds++;
              return Text('count ${context.read<_Counter>().value}');
            },
          ),
        ),
      ),
    );
  }

  Future<void> pushCover(WidgetTester tester) async {
    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    navigator.push(
      MaterialPageRoute<void>(builder: (_) => const Text('cover')),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('builds again on every change while shown', (tester) async {
    await pumpHome(tester);

    counter.increment();
    await tester.pump();
    counter.increment();
    await tester.pump();

    expect(find.text('count 2'), findsOneWidget);
    expect(builds, 3);
  });

  testWidgets('keeps what it built while covered, and catches up once shown', (
    tester,
  ) async {
    await pumpHome(tester);
    await pushCover(tester);
    final buildsWhenCovered = builds;

    for (var i = 0; i < 5; i++) {
      counter.increment();
      await tester.pump();
    }
    expect(builds, buildsWhenCovered);

    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await tester.pumpAndSettle();

    expect(find.text('count 5'), findsOneWidget);
    expect(builds, buildsWhenCovered + 1);
  });

  testWidgets('outside any route, builds on every change', (tester) async {
    counter = _Counter();
    builds = 0;
    await tester.pumpWidget(
      ChangeNotifierProvider<_Counter>.value(
        value: counter,
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: WatchWhileShown<_Counter>(
            builder: (context) {
              builds++;
              return Text('count ${context.read<_Counter>().value}');
            },
          ),
        ),
      ),
    );

    counter.increment();
    await tester.pump();

    expect(find.text('count 1'), findsOneWidget);
    expect(builds, 2);
  });
}
