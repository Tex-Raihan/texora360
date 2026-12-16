/// The lightweight shape for the company index/list page. No backend
/// endpoint exists for companies yet, so [CompanyListNotifier] serves mock
/// rows shaped like this until a real API is wired up.
class CompanySummary {
  final int id;
  final String companyName;
  final String shortName;
  final String address;
  final String contactPersonName;
  final String email;
  final String phoneNumber;
  final String country;
  final String region;

  const CompanySummary({
    required this.id,
    this.companyName = '',
    this.shortName = '',
    this.address = '',
    this.contactPersonName = '',
    this.email = '',
    this.phoneNumber = '',
    this.country = '',
    this.region = '',
  });
}
