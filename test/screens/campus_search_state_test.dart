import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/screens/admin/campus_search_state.dart';

class _List extends StatefulWidget {
  const _List();
  @override
  State<_List> createState() => _ListState();
}

class _ListState extends CampusSearchState<_List> {
  final requests = <Completer<CampusRows>>[];
  @override
  String get initialCampus => 'A';
  @override
  String get loadError => 'Load failed';
  @override
  CampusFetch get fetchRows => (id, {query, required forceRefresh}) {
    final pending = Completer<CampusRows>();
    requests.add(pending);
    return pending.future;
  };
  @override
  Widget build(BuildContext context) => const SizedBox();
}

void main() {
  testWidgets('failed campus switch and late results never expose old rows', (
    tester,
  ) async {
    await tester.pumpWidget(const _List());
    final state = tester.state<_ListState>(find.byType(_List));
    state.requests.single.complete([
      {'campus': 'A'},
    ]);
    await tester.pump();
    expect(state.rows, isNotEmpty);
    final refresh = state.loadRows();
    state.switchCampus('B');
    state.requests.last.completeError(Exception('offline'));
    await tester.pump();
    expect(state.loading, isFalse);
    expect(state.rows, isEmpty);
    state.requests[1].complete([
      {'campus': 'A'},
    ]);
    await refresh;
    expect(state.rows, isEmpty);
  });
}
