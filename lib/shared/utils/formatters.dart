class Formatters {
  static String currency(num amount, {String symbol = 'FCFA'}) {
    final numVal = amount.toInt();
    final s = numVal.toString();
    final buffer = StringBuffer();
    int count = 0;
    for (int i = s.length - 1; i >= 0; i--) {
      buffer.write(s[i]);
      count++;
      if (count % 3 == 0 && i > 0) {
        buffer.write(' ');
      }
    }
    final formatted = buffer.toString().split('').reversed.join('');
    return '$formatted $symbol';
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
    } else if (minutes < 43200) {
      final days = minutes ~/ 1440;
      return days == 1 ? '1 jour (24h)' : '$days jours';
    } else {
      final months = minutes ~/ 43200;
      final remDays = (minutes % 43200) ~/ 1440;
      if (remDays == 0) {
        return months == 1 ? '1 mois (30j)' : '$months mois';
      } else {
        return months == 1 ? '1 mois $remDays j' : '$months mois $remDays j';
      }
    }
  }

  static String date(DateTime dateTime) {
    final d = dateTime.day.toString().padLeft(2, '0');
    final m = dateTime.month.toString().padLeft(2, '0');
    final y = dateTime.year;
    final h = dateTime.hour.toString().padLeft(2, '0');
    final min = dateTime.minute.toString().padLeft(2, '0');
    return '$d/$m/$y $h:$min';
  }

  static String dateOnly(DateTime dateTime) {
    final d = dateTime.day.toString().padLeft(2, '0');
    final m = dateTime.month.toString().padLeft(2, '0');
    final y = dateTime.year;
    return '$d/$m/$y';
  }
}
