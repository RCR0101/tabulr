import 'package:flutter/material.dart';
import '../../services/data/campus_service.dart';
import '../../services/ui/toast_service.dart';
import '../../utils/debouncer.dart';

typedef CampusRows = List<Map<String, dynamic>>;
typedef CampusFetch =
    Future<CampusRows> Function(
      String campusId, {
      String? query,
      required bool forceRefresh,
    });

/// Campus-scoped admin lists with a fresh read on entry and cached search.
abstract class CampusSearchState<T extends StatefulWidget> extends State<T> {
  CampusFetch get fetchRows;
  String get loadError;
  String get initialCampus => CampusService.campusId;

  final searchController = TextEditingController();
  final _debounce = Debouncer(duration: const Duration(milliseconds: 400));
  late String campusId = initialCampus;
  CampusRows rows = [];
  bool loading = true;
  int _request = 0;

  @override
  void initState() {
    super.initState();
    loadRows(force: true);
  }

  @override
  void dispose() {
    searchController.dispose();
    _debounce.dispose();
    super.dispose();
  }

  void searchChanged(String _) => _debounce.run(loadRows);

  void switchCampus(String id) {
    if (id == campusId) return;
    campusId = id;
    // A failed read must never leave another campus's rows editable.
    rows = [];
    loadRows();
  }

  Future<void> loadRows({bool force = false}) async {
    if (!mounted) return;
    _debounce.cancel();
    final request = ++_request;
    setState(() => loading = true);
    try {
      final query = searchController.text.trim();
      final result = await fetchRows(
        campusId,
        query: query.isEmpty ? null : query,
        forceRefresh: force,
      );
      if (!mounted || request != _request) return;
      rows = result;
    } catch (_) {
      if (!mounted || request != _request) return;
      ToastService.showError(loadError);
    }
    setState(() => loading = false);
  }
}
