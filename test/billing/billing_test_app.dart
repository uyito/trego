import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:trego/billing/billing_provider.dart';

import '../helpers/test_app.dart';

/// [testAppWithAuth] plus a [BillingProvider].
Widget billingApp(
  Widget child,
  BillingProvider billing, {
  ThemeMode mode = ThemeMode.dark,
  Map<String, dynamic>? user = const {'uid': 'me', 'email': 'me@example.com'},
}) =>
    ChangeNotifierProvider<BillingProvider>.value(
      value: billing,
      child: testAppWithAuth(child, mode: mode, user: user),
    );
