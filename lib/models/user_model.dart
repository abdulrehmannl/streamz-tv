class UserModel {
  final String username;
  final String password;
  final String serverUrl;
  final String status;
  final DateTime? expiryDate;

  UserModel({
    required this.username,
    required this.password,
    required this.serverUrl,
    required this.status,
    this.expiryDate,
  });

  factory UserModel.fromJson(Map<String, dynamic> json, String serverUrl) {
    // FIX: Use int.tryParse instead of int.parse for exp_date.
    // The Xtream Codes API can return null, "", or a non-numeric string
    // for exp_date. int.parse throws a FormatException in those cases.
    // int.tryParse returns null safely, which we treat as no expiry.
    DateTime? expiryDate;
    final rawExpDate = json['user_info']['exp_date'];
    if (rawExpDate != null) {
      final ts = int.tryParse(rawExpDate.toString());
      if (ts != null) {
        expiryDate = DateTime.fromMillisecondsSinceEpoch(ts * 1000);
      }
    }

    return UserModel(
      username:   json['user_info']['username']  ?? '',
      password:   json['user_info']['password']  ?? '',
      serverUrl:  serverUrl,
      status:     json['user_info']['auth'] == 1 ? 'Active' : 'Banned',
      expiryDate: expiryDate,
    );
  }
}