import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/core/navigation/top_page.dart';

void main() {
  testWidgets('a navigator first built outside a frame can be listened to', (
    tester,
  ) async {
    final observer = TopPageObserver();
    var started = false;
    late StateSetter setState;
    await tester.pumpWidget(
      StatefulBuilder(
        builder: (context, set) {
          setState = set;
          if (!started) return const SizedBox();
          return MaterialApp(
            navigatorObservers: [observer],
            builder: (context, child) => ValueListenableBuilder(
              valueListenable: observer.topPage,
              builder: (context, page, _) => Column(
                children: [
                  Text('On $page'),
                  Expanded(child: child!),
                ],
              ),
            ),
            home: const SizedBox(),
          );
        },
      ),
    );

    // Build without a frame, as runApp does for the app's first build.
    setState(() => started = true);
    tester.binding.buildOwner!.buildScope(tester.binding.rootElement!);
    expect(tester.takeException(), isNull);

    await tester.pump();
    expect(find.text('On /'), findsOneWidget);
  });
}
