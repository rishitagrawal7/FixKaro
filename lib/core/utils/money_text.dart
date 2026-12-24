/// Rupees as the server holds them: paise are shown when there are any, never rounded away.
String rupeeText(num rupees) => rupees.toStringAsFixed((rupees * 100).round() % 100 == 0 ? 0 : 2);
