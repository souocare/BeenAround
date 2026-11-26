enum AdministrationFailure { unauthorized, forbidden, unavailable, unexpected }

class AdministrationException implements Exception {
  const AdministrationException(this.failure);

  final AdministrationFailure failure;
}
