/// One CDC requirement: a single course, or a choice the student takes one of.
/// Stored in the `cdcs` arrays as `CS F211|CS F213`, since Firestore can't nest
/// arrays.
class CdcSlot {
  const CdcSlot(this.options);

  /// The courses this slot can be satisfied by, in the order the admin listed
  /// them. Never empty.
  final List<String> options;

  static const String separator = '|';

  /// Parses one stored entry. Returns null for an entry that holds no usable
  /// code at all (an empty string, a stray separator), which callers drop.
  static CdcSlot? tryParse(String raw) {
    final options = raw
        .split(separator)
        .map((o) => o.trim())
        .where((o) => o.isNotEmpty)
        .toList();
    return options.isEmpty ? null : CdcSlot(options);
  }

  static List<CdcSlot> parseAll(Iterable<String> raw) {
    final slots = <CdcSlot>[];
    for (final entry in raw) {
      final slot = tryParse(entry);
      if (slot != null) slots.add(slot);
    }
    return slots;
  }

  /// Every course named by [raw], with choices flattened to all their
  /// alternatives.
  static List<String> expandAll(Iterable<String> raw) =>
      [for (final slot in parseAll(raw)) ...slot.options];

  /// The courses the student actually takes, given their picks. A choice nobody
  /// picked is left out, and each pick answers only one slot.
  static List<String> resolveAll(Iterable<String> raw, Set<String> chosen) =>
      resolveSlots(parseAll(raw), chosen);

  /// [resolveAll] for callers that already hold parsed slots.
  static List<String> resolveSlots(
    Iterable<CdcSlot> slots,
    Set<String> chosen,
  ) {
    final unused = {...chosen};
    final codes = <String>[];
    for (final slot in slots) {
      if (!slot.isChoice) {
        codes.add(slot.options.first);
        continue;
      }
      for (final option in slot.options) {
        if (unused.remove(option)) {
          codes.add(option);
          break;
        }
      }
    }
    return codes;
  }

  bool get isChoice => options.length > 1;

  /// The single course this slot means, or null when it is an unanswered
  /// choice.
  String? resolve(Set<String> chosen) {
    if (!isChoice) return options.first;
    for (final option in options) {
      if (chosen.contains(option)) return option;
    }
    return null;
  }

  String encode() => options.join(separator);

  @override
  String toString() => encode();

  @override
  bool operator ==(Object other) =>
      other is CdcSlot &&
      other.options.length == options.length &&
      _sameOrder(other.options);

  bool _sameOrder(List<String> other) {
    for (var i = 0; i < options.length; i++) {
      if (options[i] != other[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hashAll(options);
}
