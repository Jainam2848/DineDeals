enum UserType {
  user,
  restaurant;

  String get value {
    switch (this) {
      case UserType.user:
        return 'user';
      case UserType.restaurant:
        return 'restaurant';
    }
  }

  static UserType fromString(String value) {
    switch (value.toLowerCase()) {
      case 'restaurant':
        return UserType.restaurant;
      case 'user':
      default:
        return UserType.user;
    }
  }
}

