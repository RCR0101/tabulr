/// An in-memory cache only the account that filled it can read.
class AccountScopedCache<T> {
  Object? _owner;
  T? _value;
  bool _hasValue = false;

  bool contains(Object? owner) => _hasValue && _owner == owner;

  T? read(Object? owner) => contains(owner) ? _value : null;

  void write(Object? owner, T value) {
    _owner = owner;
    _value = value;
    _hasValue = true;
  }

  void clear() {
    _owner = null;
    _value = null;
    _hasValue = false;
  }
}
