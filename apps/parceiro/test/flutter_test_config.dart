import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:scapematch/core/ui/scape_logo.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> testExecutable(Future<void> Function() testMain) async {
  TestWidgetsFlutterBinding.ensureInitialized();
  await ScapeLogo.bindMarkForBundle();
  await initializeDateFormatting('pt_BR');
  SharedPreferences.setMockInitialValues({});
  await testMain();
}
