Future<bool> available() async => false;
void connect(
  String plan,
  void Function(String) receive, {
  required bool open,
}) {}
void disconnect() {}
