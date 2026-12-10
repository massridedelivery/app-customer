import 'package:customer_app/features/live_ride/data/repositories/driver_profile_repository_impl.dart';
import 'package:customer_app/features/live_ride/domain/models/customer_jobs_active_model.dart';
import 'package:customer_app/features/live_ride/domain/repositories/i_driver_profile_repository.dart';
import 'package:customer_app/features/live_ride/presentation/screens/payment_summary_screen.dart';
import 'package:customer_app/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _Repo implements IDriverProfileRepository {
  final asked = <String>[];

  @override
  Future<CustomerJobsActiveModel> getDriverProfile() async =>
      throw Exception('NO_ACTIVE_JOB');

  @override
  Future<String?> getJobStatus(String jobId) async => 'COMPLETED';

  @override
  Future<CustomerJobsActiveModel?> getJob(String jobId) async {
    asked.add(jobId);
    return CustomerJobsActiveModel(
      id: jobId,
      status: 'COMPLETED',
      fare: 120,
      paymentMethod: 'CASH',
    );
  }
}

/// Reopening the app after a cash ride ended (or tapping "ride completed")
/// lands on the payment summary with no ride handed over: it reads the ride
/// itself instead of showing ฿0.
void main() {
  testWidgets('opened without the ride: loads it and shows its fare', (
    tester,
  ) async {
    final repo = _Repo();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [driverProfileRepositoryProvider.overrideWithValue(repo)],
        child: MaterialApp(
          locale: const Locale('th'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const PaymentSummaryScreen(jobId: 'j1'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(repo.asked, ['j1']);
    expect(find.text('฿120'), findsWidgets);
    expect(find.text('฿0'), findsNothing);
  });
}
