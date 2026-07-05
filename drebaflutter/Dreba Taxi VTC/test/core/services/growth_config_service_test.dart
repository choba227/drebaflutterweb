import 'package:flutter_test/flutter_test.dart';

import 'package:dreba_taxi_vtc/core/models/growth_config_model.dart';
import 'package:dreba_taxi_vtc/core/services/growth_config_service.dart';

void main() {
  test('GrowthConfig defaults', () {
    const cfg = GrowthConfig();
    expect(cfg.driverMinBalanceFcfa, 2000);
    expect(cfg.clientFreeCancelMinutes, 5);
    expect(cfg.clientCancelPenaltyFcfa, 100);
  });

  test('GrowthConfigService exposes cached config', () {
    expect(GrowthConfigService.config.driverMinBalanceFcfa, 2000);
  });
}
