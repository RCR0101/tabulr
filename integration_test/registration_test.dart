import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import '../test/helpers/registration_flow.dart';
import '../test/helpers/planning_profile.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  // Let the device schedule animation frames between tester pumps.
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;
  testWidgets('offline registration session', (tester) async {
    tester.testTextInput.register();
    addTearDown(tester.testTextInput.unregister);
    Future<void> measure(String name, Future<void> Function() action) =>
        binding.watchPerformance(action, reportKey: name);
    await registrationFlow(tester, measure);
    final times = await planningProfile(tester, measure);
    binding.reportData!['generator_us'] = times;
  });
}
