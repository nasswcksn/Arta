import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';

import 'app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Load Indonesian date symbols (id_ID) before the first frame.
  await initializeDateFormatting('id_ID');
  runApp(const ProviderScope(child: ArtaApp()));
}
