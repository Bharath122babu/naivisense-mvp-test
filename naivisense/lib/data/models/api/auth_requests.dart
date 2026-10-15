class LoginRequest {
  final String phone;
  final String password;

  const LoginRequest({required this.phone, required this.password});

  Map<String, dynamic> toJson() => {'phone': phone, 'password': password};
}

class RegisterRequest {
  final String name;
  final String centerName;
  final String phone;
  final String email;
  final String password;

  const RegisterRequest({
    required this.name,
    required this.centerName,
    required this.phone,
    required this.email,
    required this.password,
  });

  Map<String, dynamic> toJson() => {
    'name': name,
    'center_name': centerName,
    'phone': phone,
    'email': email,
    'password': password,
    'role': 'center_head',
  };
}
