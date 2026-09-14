import 'package:intl/intl.dart';

class Formatters {
  static String currency(num amount, {String symbol = 'FCFA'}) {
    final formatter = NumberFormat('#,##0', 'fr_FR');
    return '${formatter.format(amount)} $symbol';
  }

  static String duration(int minutes) {
    if (minutes < 60) {
      return '$minutes min';
    } else if (minutes == 60) {
      return '1 heure';
    } else if (minutes < 1440) {
      final hours = minutes ~/ 60;
      final remMin = minutes % 60;
      return remMin == 0 ? '$hours heures' : '$hours h $remMin min';
    } else {
      final days = minutes ~/ 1440;
      return days == 1 ? '1 jour (24h)' : '$days jours';
    }
  }

  static String date(DateTime dateTime) {
    final formatter = DateFormat('dd/MM/yyyy HH:mm', 'fr_FR');
    return formatter.format(dateTime);
  }

  static String dateOnly(DateTime dateTime) {
    final formatter = DateFormat('dd/MM/yyyy', 'fr_FR');
    return formatter.format(dateTime);
  }
}
