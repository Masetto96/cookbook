import 'dart:async';

import 'package:cookbook/ui/theme.dart';
import 'package:google_fonts/google_fonts.dart';

/// Tests run without the network: no Google Fonts.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  useGoogleFonts = false;
  GoogleFonts.config.allowRuntimeFetching = false;
  await testMain();
}
