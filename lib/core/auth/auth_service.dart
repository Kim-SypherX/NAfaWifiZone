import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../api/api_client.dart';
import '../api/endpoints.dart';
import '../models/user_model.dart';

class AuthService extends ChangeNotifier {
  final ApiClient _apiClient = ApiClient();
  final FlutterSecureStorage _secureStorage = const FlutterSecureStorage();

  UserModel? _currentUser;
  String? _token;
  bool _isLoading = false;
  String? _errorMessage;

  UserModel? get currentUser => _currentUser;
  String? get token => _token;
  bool get isAuthenticated => _currentUser != null && _token != null;
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;

  ApiClient get apiClient => _apiClient;

  Future<bool> login(String email, String password) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final response = await _apiClient.post(
        Endpoints.login,
        data: {
          'email': email.trim(),
          'password': password,
        },
      );

      if (response.statusCode == 200 && response.data['success'] == true) {
        _token = response.data['token'];
        _currentUser = UserModel.fromJson(response.data['user']);

        // Sauvegarde sécurisée
        await _secureStorage.write(key: 'jwt_token', value: _token);
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('user_data', jsonEncode(_currentUser!.toJson()));

        _isLoading = false;
        notifyListeners();
        return true;
      } else {
        _errorMessage = response.data['message'] ?? 'Erreur d\'authentification.';
      }
    } catch (e) {
      _errorMessage = e.toString().replaceAll('Exception: ', '');
    }

    _isLoading = false;
    notifyListeners();
    return false;
  }

  /// Démonstration rapide : connexion locale avec rôles prédéfinis sans bloquer si le backend est hors ligne
  Future<void> demoLogin(UserRole role) async {
    _isLoading = true;
    notifyListeners();

    await Future.delayed(const Duration(milliseconds: 400));

    switch (role) {
      case UserRole.admin:
        _currentUser = UserModel(
          id: 'admin-demo-1',
          nom: 'Administrateur Principal',
          email: 'admin@nafawifi.com',
          role: UserRole.admin,
        );
        break;
      case UserRole.proprietaire:
        _currentUser = UserModel(
          id: 'proprio-demo-1',
          nom: 'Mamadou Diop',
          email: 'proprio@nafawifi.com',
          role: UserRole.proprietaire,
        );
        break;
      case UserRole.agent:
        _currentUser = UserModel(
          id: 'agent-demo-1',
          nom: 'Fatou Ndiaye (Guichet)',
          email: 'agent@nafawifi.com',
          role: UserRole.agent,
          siteId: 'site-demo-1',
          siteNom: 'WiFi Zone Dakar Plateau',
        );
        break;
    }

    _token = 'demo_jwt_token_${role.name}';
    await _secureStorage.write(key: 'jwt_token', value: _token);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('user_data', jsonEncode(_currentUser!.toJson()));

    _isLoading = false;
    notifyListeners();
  }

  Future<void> tryAutoLogin() async {
    try {
      final savedToken = await _secureStorage.read(key: 'jwt_token');
      final prefs = await SharedPreferences.getInstance();
      final userDataStr = prefs.getString('user_data');

      if (savedToken != null && userDataStr != null) {
        _token = savedToken;
        _currentUser = UserModel.fromJson(jsonDecode(userDataStr));
        notifyListeners();
      }
    } catch (_) {
      // Ignorer l'erreur d'auto login
    }
  }

  Future<void> logout() async {
    _token = null;
    _currentUser = null;
    await _secureStorage.delete(key: 'jwt_token');
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('user_data');
    notifyListeners();
  }
}
