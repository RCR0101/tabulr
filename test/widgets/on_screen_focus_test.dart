import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/widgets/common/on_screen_focus.dart';

/// Asks for the first place to focus while the buttons beside it are going, as
/// Chrome does when the focused one is removed.
class _AsksWhileGoing extends StatefulWidget {
  const _AsksWhileGoing(this.ask);
  final VoidCallback ask;
  @override
  State<_AsksWhileGoing> createState() => _AsksWhileGoingState();
}

class _AsksWhileGoingState extends State<_AsksWhileGoing> {
  @override
  void deactivate() {
    super.deactivate();
    widget.ask();
  }

  @override
  Widget build(BuildContext context) => TextButton(onPressed: () {}, child: const Text('going'));
}

void main() {
  testWidgets('focus goes to a button that is still there', (tester) async {
    final scope = FocusScopeNode();
    addTearDown(scope.dispose);
    final found = <String?>[];
    Widget app({required bool all}) => MaterialApp(
      home: FocusTraversalGroup(
        policy: OnScreenFocus(),
        child: FocusScope(
          node: scope,
          child: Column(children: [
            if (all)
              _AsksWhileGoing(() {
                final first = ReadingOrderTraversalPolicy().findFirstFocus(scope, ignoreCurrentFocus: true);
                found.add(first?.debugLabel);
              }),
            Focus(debugLabel: 'stays', child: const SizedBox(width: 50, height: 50)),
          ]),
        ),
      ),
    );
    await tester.pumpWidget(app(all: true));
    await tester.pumpWidget(app(all: false));
    expect(tester.takeException(), isNull);
    expect(found, ['stays']);
  });
}
