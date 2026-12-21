/// Reads whether the app runs in an Android work profile.
// One method today, and it stays an interface so there is something to fake.
// ignore: one_member_abstracts
abstract interface class WorkProfileReader {
  /// True in a work profile. False in a personal profile, and when the phone
  /// cannot say. Never throws.
  Future<bool> isWorkProfile();
}
