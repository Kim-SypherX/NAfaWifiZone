import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../api/api_client.dart';
import '../api/endpoints.dart';

class ServerDiscoveryService extends ChangeNotifier {
  static final ServerDiscoveryService _instance = ServerDiscoveryService._internal();
  factory ServerDiscoveryService() => _instance;

  ServerDiscoveryService._internal();

  static const String _prefKey = 'custom_server_base_url';
  static const int _discoveryPort = 3555;
  static const String _discoveryMsg = 'NAFA_DISCOVER_SERVER';
  static const String _fallbackDefaultIp = '192.168.11.135';

  String _currentServerUrl = Endpoints.baseUrl;
  bool _isConnected = false;
  bool _isSearching = false;
  String? _statusMessage;
  String? _lastError;

  String get currentServerUrl => _currentServerUrl;
  bool get isConnected => _isConnected;
  bool get isSearching => _isSearching;
  String? get statusMessage => _statusMessage;
  String? get lastError => _lastError;

  /// Initialisation au démarrage de l'application
  Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    final savedUrl = prefs.getString(_prefKey);

    if (savedUrl != null && savedUrl.isNotEmpty) {
      _currentServerUrl = savedUrl;
      Endpoints.setBaseUrl(savedUrl);
      ApiClient().updateBaseUrl(savedUrl);
    }

    // Tester l'URL actuelle
    final ok = await _pingServer(_currentServerUrl);
    if (ok) {
      _isConnected = true;
      _statusMessage = 'Connecté au serveur ($_currentServerUrl)';
      notifyListeners();
    } else {
      // Si la connexion échoue, tenter l'auto-découverte Wi-Fi en arrière-plan
      await autoDiscoverServer();
    }
  }

  /// Ping rapide sur la route /health du serveur
  Future<bool> _pingServer(String baseUrl, {int timeoutMs = 2000}) async {
    try {
      var sanitized = baseUrl.trim();
      if (sanitized.endsWith('/')) {
        sanitized = sanitized.substring(0, sanitized.length - 1);
      }
      final dio = Dio(
        BaseOptions(
          connectTimeout: Duration(milliseconds: timeoutMs),
          receiveTimeout: Duration(milliseconds: timeoutMs),
        ),
      );
      final response = await dio.get('$sanitized/health');
      if (response.statusCode == 200 &&
          response.data != null &&
          (response.data['status'] == 'ok' || response.data['service'] != null)) {
        return true;
      }
    } catch (_) {}
    return false;
  }

  /// Recherche automatique du serveur sur le réseau local Wi-Fi
  Future<bool> autoDiscoverServer() async {
    if (_isSearching) return _isConnected;

    _isSearching = true;
    _lastError = null;
    _statusMessage = 'Recherche du serveur sur le réseau...';
    notifyListeners();

    try {
      if (kIsWeb) {
        // Sur le Web (Chrome), tester localhost et adresses IP du réseau local
        const webCandidates = [
          'http://localhost:3000',
          'http://127.0.0.1:3000',
          'http://192.168.11.119:3000',
          'http://192.168.11.135:3000',
        ];
        for (final candidate in webCandidates) {
          if (await _pingServer(candidate, timeoutMs: 1500)) {
            await _applyNewServerUrl(candidate);
            _isSearching = false;
            _isConnected = true;
            _statusMessage = 'Connecté au serveur ($candidate)';
            notifyListeners();
            return true;
          }
        }
      } else {
        // En mode Mobile / Desktop natif
        // 1. Découverte par Broadcast UDP sur le port 3555
        final discoveredIp = await _listenUdpBroadcast(timeout: const Duration(milliseconds: 2500));
        if (discoveredIp != null) {
          final candidateUrl = 'http://$discoveredIp:3000';
          if (await _pingServer(candidateUrl)) {
            await _applyNewServerUrl(candidateUrl);
            _isSearching = false;
            _isConnected = true;
            _statusMessage = 'Serveur détecté avec succès ($candidateUrl)';
            notifyListeners();
            return true;
          }
        }

        // 2. Fallback direct sur les IPs du serveur
        for (final ip in ['192.168.11.119', _fallbackDefaultIp]) {
          final fallbackUrl = 'http://$ip:3000';
          if (await _pingServer(fallbackUrl, timeoutMs: 2000)) {
            await _applyNewServerUrl(fallbackUrl);
            _isSearching = false;
            _isConnected = true;
            _statusMessage = 'Connecté au serveur ($fallbackUrl)';
            notifyListeners();
            return true;
          }
        }

        // 3. Fallback localhost
        const localUrl = 'http://localhost:3000';
        if (await _pingServer(localUrl, timeoutMs: 1000)) {
          await _applyNewServerUrl(localUrl);
          _isSearching = false;
          _isConnected = true;
          _statusMessage = 'Connecté en local ($localUrl)';
          notifyListeners();
          return true;
        }

        // 4. Balayage rapide du sous-réseau local si l'appareil a une IP Wi-Fi
        final subnetFound = await _scanSubnetCandidates();
        if (subnetFound != null) {
          await _applyNewServerUrl(subnetFound);
          _isSearching = false;
          _isConnected = true;
          _statusMessage = 'Serveur local détecté ($subnetFound)';
          notifyListeners();
          return true;
        }
      }
    } catch (e) {
      _lastError = 'Erreur lors de la recherche: $e';
    }

    _isSearching = false;
    _isConnected = false;
    _statusMessage = 'Aucun serveur détecté.';
    notifyListeners();
    return false;
  }

  /// Écoute des paquets UDP de découverte
  Future<String?> _listenUdpBroadcast({required Duration timeout}) async {
    if (kIsWeb) return null;
    RawDatagramSocket? socket;
    final completer = Completer<String?>();

    try {
      socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
      socket.broadcastEnabled = true;

      // Envoyer le message de découverte à l'adresse de broadcast globale
      final msgBytes = utf8.encode(_discoveryMsg);
      socket.send(msgBytes, InternetAddress('255.255.255.255'), _discoveryPort);

      // Envoyer aussi sur le broadcast spécifique des interfaces locales
      try {
        final interfaces = await NetworkInterface.list(type: InternetAddressType.IPv4);
        for (final iface in interfaces) {
          for (final addr in iface.addresses) {
            if (!addr.isLoopback) {
              final parts = addr.address.split('.');
              if (parts.length == 4) {
                final subnetBroadcast = '${parts[0]}.${parts[1]}.${parts[2]}.255';
                socket.send(msgBytes, InternetAddress(subnetBroadcast), _discoveryPort);
              }
            }
          }
        }
      } catch (_) {}

      // Écouter la réponse
      socket.listen((RawSocketEvent event) {
        if (event == RawSocketEvent.read) {
          final datagram = socket?.receive();
          if (datagram != null) {
            try {
              final responseText = utf8.decode(datagram.data);
              final json = jsonDecode(responseText);
              if (json is Map && json['service'] == 'nafa-wifi-backend') {
                // Récupérer l'adresse de l'expéditeur ou la première IP déclarée
                String? serverIp;
                if (json['ips'] is List && (json['ips'] as List).isNotEmpty) {
                  serverIp = (json['ips'] as List).first.toString();
                } else {
                  serverIp = datagram.address.address;
                }
                if (!completer.isCompleted) {
                  completer.complete(serverIp);
                }
              }
            } catch (_) {}
          }
        }
      });

      // Timeout si aucune réponse
      Timer(timeout, () {
        if (!completer.isCompleted) {
          completer.complete(null);
        }
      });
    } catch (_) {
      if (!completer.isCompleted) {
        completer.complete(null);
      }
    }

    final result = await completer.future;
    try {
      socket?.close();
    } catch (_) {}

    return result;
  }

  /// Balayage rapide de candidats sur le même sous-réseau
  Future<String?> _scanSubnetCandidates() async {
    if (kIsWeb) return null;
    try {
      final interfaces = await NetworkInterface.list(type: InternetAddressType.IPv4);
      String? localIp;
      for (final iface in interfaces) {
        for (final addr in iface.addresses) {
          if (!addr.isLoopback && !addr.isLinkLocal) {
            localIp = addr.address;
            break;
          }
        }
        if (localIp != null) break;
      }

      if (localIp == null) return null;
      final parts = localIp.split('.');
      if (parts.length != 4) return null;

      final prefix = '${parts[0]}.${parts[1]}.${parts[2]}';

      // Tester en parallèle quelques cibles probables (passerelle .1, et machine serveur actuelle .135)
      final candidates = <String>[
        'http://$_fallbackDefaultIp:3000',
        'http://$prefix.1:3000',
        'http://$prefix.100:3000',
        'http://$prefix.2:3000',
      ];

      for (final candidate in candidates) {
        if (await _pingServer(candidate, timeoutMs: 1200)) {
          return candidate;
        }
      }
    } catch (_) {}
    return null;
  }

  /// Configuration manuelle de l'URL du serveur
  Future<bool> setManualServerUrl(String input) async {
    _isSearching = true;
    _lastError = null;
    notifyListeners();

    var cleaned = input.trim();
    if (!cleaned.startsWith('http://') && !cleaned.startsWith('https://')) {
      cleaned = 'http://$cleaned';
    }
    // Ajouter le port 3000 par défaut si non spécifié
    final uri = Uri.tryParse(cleaned);
    if (uri != null && uri.port == 0) {
      cleaned = '$cleaned:3000';
    }

    final ok = await _pingServer(cleaned, timeoutMs: 3000);
    if (ok) {
      await _applyNewServerUrl(cleaned);
      _isConnected = true;
      _isSearching = false;
      _statusMessage = 'Connecté au serveur ($cleaned)';
      notifyListeners();
      return true;
    } else {
      _isConnected = false;
      _isSearching = false;
      _lastError = 'Impossible de contacter le serveur à l\'adresse : $cleaned';
      _statusMessage = 'Connexion échouée';
      notifyListeners();
      return false;
    }
  }

  /// Applique et sauvegarde la nouvelle URL
  Future<void> _applyNewServerUrl(String newUrl) async {
    _currentServerUrl = newUrl;
    Endpoints.setBaseUrl(newUrl);
    ApiClient().updateBaseUrl(newUrl);

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefKey, newUrl);
  }
}
