/// A set of branches that share the same first-year CDCs (1-1 and 1-2). A
/// branch belongs to at most one group.
class BranchGroup {
  String id;
  String name;
  List<String> sem11;
  List<String> sem12;
  List<String> branches;

  BranchGroup({
    required this.id,
    required this.name,
    required this.sem11,
    required this.sem12,
    required this.branches,
  });

  factory BranchGroup.fromMap(Map<String, dynamic> data) {
    return BranchGroup(
      id: data['id'] as String? ?? '',
      name: data['name'] as String? ?? '',
      sem11: List<String>.from(data['1-1'] as List? ?? []),
      sem12: List<String>.from(data['1-2'] as List? ?? []),
      branches: List<String>.from(data['branches'] as List? ?? []),
    );
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'name': name,
        '1-1': sem11,
        '1-2': sem12,
        'branches': branches,
      };

  BranchGroup copy() => BranchGroup(
        id: id,
        name: name,
        sem11: List<String>.from(sem11),
        sem12: List<String>.from(sem12),
        branches: List<String>.from(branches),
      );
}
