class AccountFieldUpdate<T> {
  const AccountFieldUpdate.unchanged() : value = null, isIncluded = false;

  const AccountFieldUpdate.set(T this.value) : isIncluded = true;

  const AccountFieldUpdate.clear() : value = null, isIncluded = true;

  final T? value;
  final bool isIncluded;
}

class AccountUpdate {
  const AccountUpdate({
    this.username = const AccountFieldUpdate.unchanged(),
    this.displayName = const AccountFieldUpdate.unchanged(),
    this.email = const AccountFieldUpdate.unchanged(),
  });

  final AccountFieldUpdate<String> username;
  final AccountFieldUpdate<String> displayName;
  final AccountFieldUpdate<String> email;

  Map<String, dynamic> toJson() {
    final result = <String, dynamic>{};

    if (username.isIncluded) {
      if (username.value == null) {
        throw StateError('Username cannot be cleared.');
      }

      result['username'] = username.value;
    }

    if (displayName.isIncluded) {
      result['display_name'] = displayName.value;
    }

    if (email.isIncluded) {
      result['email'] = email.value;
    }

    return result;
  }
}
